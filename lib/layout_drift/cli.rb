# frozen_string_literal: true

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
      Detector.new(SelectorSet.from_file(selectors_path)).compare(baseline, current)
    end
    private :report

    def usage
      warn 'usage: layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE'
      2
    end
    private :usage
  end
end
