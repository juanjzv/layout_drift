# frozen_string_literal: true

module LayoutDrift
  # Runs `layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE` and
  # `layout_drift collect PAGES_DIR`.
  #
  # The `layout_drift` executable calls {.run} and exits with that status.
  # For `check`: exit 0 when no selector broke, even if one changed, and 1 when a selector broke.
  # For `collect`: exit 0 when at least one page was stored and none failed,
  # 1 when a page failed, none was stored, or MongoDB was unreachable. Exit 2 when the arguments, the files or
  # `MONGODB_URI` are wrong.
  #
  # @example Check two saved pages
  #   LayoutDrift::CLI.run(%w[check baseline.html new.html selectors.yml])
  class CLI
    # Usage line for `check`.
    CHECK_USAGE = 'usage: layout_drift check BASELINE_FILE NEW_FILE SELECTORS_FILE'
    # Usage line for `collect`.
    COLLECT_USAGE = 'usage: layout_drift collect PAGES_DIR'
    # Message for a missing `MONGODB_URI` or one with no database name.
    URI_MESSAGE = 'MONGODB_URI is missing or has no database name'

    # @param argv [Array<String>] command name and arguments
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
      dispatch
    rescue Mongo::Error
      warn 'MongoDB was unreachable'
      1
    rescue SystemCallError, Psych::SyntaxError, Error,
           Nokolexbor::XPath::SyntaxError, Nokolexbor::Lexbor::UnexpectedDataError => e
      warn e.message.to_s.lines.first.to_s.strip
      2
    end

    def dispatch
      case @argv.first
      when 'check' then run_check
      when 'collect' then run_collect
      else usage_both
      end
    end
    private :dispatch

    def run_check
      return usage_line(CHECK_USAGE) unless @argv.length == 4

      result = report
      puts PlainText.render(result)
      result.broken.empty? ? 0 : 1
    end
    private :run_check

    def run_collect
      return usage_line(COLLECT_USAGE) unless @argv.length == 2
      return usage_line(URI_MESSAGE) unless database_configured?(ENV['MONGODB_URI'])

      Mongoid.load_configuration(clients: { default: { uri: ENV.fetch('MONGODB_URI') } })
      Collector::Run.call(@argv[1], sleeper: ->(seconds) { sleep(seconds) })
    end
    private :run_collect

    def report
      _command, baseline_path, new_path, selectors_path = @argv
      baseline = File.read(baseline_path)
      current = File.read(new_path)
      Detector.new(SelectorSet.from_file(selectors_path)).compare(baseline, current)
    end
    private :report

    def usage_both
      warn "#{CHECK_USAGE}\n#{COLLECT_USAGE}"
      2
    end
    private :usage_both

    def usage_line(text)
      warn text
      2
    end
    private :usage_line

    def database_configured?(value)
      scheme, rest = value.to_s.split('://', 2)
      return false unless %w[mongodb mongodb+srv].include?(scheme)
      return false if rest.nil? || rest.empty?

      path = rest.split('?', 2).first.to_s
      slash = path.index('/')
      slash && !path[(slash + 1)..].empty?
    end
    private :database_configured?
  end
end
