# frozen_string_literal: true

module LayoutDrift
  module Collector
    # One named URL and the selectors checked for it.
    Page = Struct.new(:name, :url, :selector_set, keyword_init: true)

    # Stores fetched pages and keeps the newest snapshots for each URL.
    class Run
      # Seven pages at four runs a day, keeping the newest 30 snapshots per URL,
      # is about a week of history and stays small enough for an Atlas M0 512 MB cluster.
      RETAIN = 30

      # Fetches every page in a directory and stores a snapshot for each page
      # that was fetched.
      #
      # @param pages_dir [String] directory of page YAML files
      # @param sleeper [#call] called with the seconds to wait
      # @param output [#puts] receives one line per page and a summary
      # @param fetcher [Fetcher, nil] replaces the default fetcher
      # @return [Integer] 0 when a page was stored and none failed, 1 when a page
      #   failed, none was stored, or MongoDB was unreachable. Skipped pages do not fail the run.
      def self.call(pages_dir, sleeper:, output: $stdout, fetcher: nil)
        new(pages_dir, sleeper:, output:, fetcher:).call
      rescue Mongo::Error
        warn 'MongoDB was unreachable'
        1
      end

      def initialize(pages_dir, sleeper:, output:, fetcher:)
        @pages = Pages.load(pages_dir)
        Snapshot.create_indexes
        @fetcher = fetcher || Fetcher.new(sleeper: sleeper)
        @output = output
        @counts = { stored: 0, skipped: 0, failed: 0 }
      end

      # @return [Integer] 0 when a page was stored and none failed, otherwise 1
      def call
        @pages.each { |page| collect(page) }
        @output.puts("stored #{@counts[:stored]}, skipped #{@counts[:skipped]}, failed #{@counts[:failed]}")
        @counts[:stored].positive? && @counts[:failed].zero? ? 0 : 1
      end

      private

      # Errors that fail one page and leave the rest of the run alone. Mongo::Error
      # is not listed: a database failure ends the run.
      def page_errors
        [
          Error, Nokolexbor::XPath::SyntaxError, Nokolexbor::Lexbor::UnexpectedDataError,
          Nokogiri::XML::XPath::SyntaxError, Nokogiri::SyntaxError
        ]
      end

      def collect(page)
        store_or_record(page)
      rescue *page_errors => e
        record(page, :failed, "#{e.class}: #{e.message.to_s.lines.first.to_s.strip}")
      end

      def store_or_record(page)
        outcome = @fetcher.fetch(page.url)
        return store(page, outcome.html) if outcome.kind == :html

        bucket = outcome.kind == :skipped ? :skipped : :failed
        record(page, bucket, outcome.reason)
      end

      def record(page, bucket, reason)
        @counts[bucket] += 1
        @output.puts("#{page.name}: #{bucket} (#{reason})")
      end

      def store(page, html)
        previous = Snapshot.where(url: page.url).order_by(captured_at: :desc).first
        snapshot = Snapshot.capture(url: page.url, html: html)
        snapshot.page = page.name
        assign_verdict(snapshot, previous, page, html)
        snapshot.save!
        trim(page.url)
        @counts[:stored] += 1
        @output.puts("#{page.name}: stored (#{snapshot.verdict})")
      end

      def assign_verdict(snapshot, previous, page, html)
        unless previous
          snapshot.verdict = 'baseline'
          return
        end

        report = Detector.new(page.selector_set).compare(previous.html, html)
        snapshot.verdict = report.verdict
        snapshot.selector_results = report.results.map { |result| result_hash(result) }
      end

      def result_hash(result)
        stored = {
          'name' => result.name,
          'status' => result.status,
          'baseline_count' => result.baseline_count,
          'new_count' => result.new_count
        }
        stored['detail'] = result.detail unless result.detail.nil?
        stored
      end

      def trim(url)
        scope = Snapshot.where(url: url).order_by(captured_at: :desc, _id: :desc)
        stale = scope.skip(self.class::RETAIN).pluck(:id)
        Snapshot.in(id: stale).delete_all
      end
    end
  end
end
