# frozen_string_literal: true

require 'yaml'

module LayoutDrift
  # Runs `layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE`.
  #
  # The `layout_drift` executable calls {.run} and exits with that status.
  # Exit 0 when every selector is ok. Exit 1 when a selector broke.
  # Exit 2 when the arguments or the files are wrong.
  #
  # @example Check two saved pages
  #   LayoutDrift::CLI.run(%w[check baseline.html new.html selectors.yml])
  class CLI
    # @param argv [Array<String>] command name and file paths
    # @return [Integer] 0, 1, or 2
    def self.run(argv)
      new(argv).run
    end

    # @param argv [Array<String>] command name and file paths
    def initialize(argv)
      @argv = argv
    end

    # @return [Integer] 0, 1, or 2
    def run
      return usage unless check?

      result = report
      puts PlainText.render(result)
      result.broken.empty? ? 0 : 1
    rescue SystemCallError, Psych::SyntaxError, Error,
           Nokolexbor::XPath::SyntaxError, Nokolexbor::Lexbor::UnexpectedDataError => e
      warn e.message.to_s.lines.first.to_s.strip
      2
    end

    def check?
      @argv.first == 'check' && @argv.length == 4
    end
    private :check?

    def report
      _command, baseline_path, new_path, selectors_path = @argv
      baseline = File.read(baseline_path)
      current = File.read(new_path)
      Detector.new(load_set(selectors_path)).compare(baseline, current)
    end
    private :report

    def usage
      warn 'usage: layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE'
      2
    end
    private :usage

    def load_set(path)
      data = YAML.safe_load_file(path)
      raise Error, 'selectors file must be a mapping' unless data.is_a?(Hash)

      set = SelectorSet.new(name: data.fetch('name'))
      selectors = data.fetch('selectors')
      raise Error, 'selectors must be a mapping' unless selectors.is_a?(Hash)

      selectors.each { |name, spec| build_selector(set, name, spec) }
      set
    rescue KeyError
      raise Error, 'selectors file needs name and selectors'
    end
    private :load_set

    def build_selector(set, name, spec)
      raise Error, "selector #{name} must be a mapping" unless spec.is_a?(Hash)
      raise Error, "selector #{name} needs one css or xpath query" unless spec.size == 1

      kind, query = spec.first
      selector = set.selectors.build(name: name.to_s, kind: kind.to_s, query: query.to_s)
      return if selector.valid?

      raise Error, selector.errors.full_messages.join(', ')
    end
    private :build_selector
  end
end
