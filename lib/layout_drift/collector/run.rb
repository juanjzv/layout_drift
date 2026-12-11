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

      def call
        @pages.each { |page| collect(page) }
        @output.puts("stored #{@counts[:stored]}, skipped #{@counts[:skipped]}, failed #{@counts[:failed]}")
        @counts[:stored].positive? ? 0 : 1
      end

      private

      def collect(page)
        outcome = @fetcher.fetch(page.url)
        return store(page, outcome.html) if outcome.kind == :html

        bucket = outcome.kind == :skipped ? :skipped : :failed
        @counts[bucket] += 1
        @output.puts("#{page.name}: #{bucket} (#{outcome.reason})")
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
        {
          'name' => result.name,
          'status' => result.status,
          'baseline_count' => result.baseline_count,
          'new_count' => result.new_count
        }
      end

      def trim(url)
        scope = Snapshot.where(url: url).order_by(captured_at: :desc, _id: :desc)
        stale = scope.skip(self.class::RETAIN).pluck(:id)
        Snapshot.in(id: stale).delete_all
      end
    end
  end
end
