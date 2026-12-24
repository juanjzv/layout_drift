# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Consecutive usable captures for one page, compared with the detector.
    class Pairs
      # @param store [Store]
      def initialize(store)
        @store = store
      end

      # @param page [Collector::Page]
      # @param manifest [Hash]
      # @return [Hash]
      def payload(page, manifest)
        captures = Array(manifest['captures'])
        stats(page, manifest, captures).merge(detail(page, manifest, captures))
      end

      private

      def stats(page, manifest, captures)
        {
          'page' => page.name,
          'url' => page.url,
          'weeks_in_window' => Array(manifest['weeks']).length,
          'captures_found' => manifest.fetch('captures_found', 0),
          'captures_fetched' => fetched_count(page.name, captures)
        }
      end

      def detail(page, manifest, captures)
        {
          'gaps' => Array(manifest['gaps']),
          'excluded' => excluded_rows(captures),
          'comparisons' => comparisons_for(page, captures)
        }
      end

      def fetched_count(page_name, captures)
        captures.count { |row| File.file?(@store.html_path(page_name, row['timestamp'])) }
      end

      def excluded_rows(captures)
        captures.filter_map { |row| excluded_row(row) }
      end

      def excluded_row(row)
        return if row['excluded'].nil?

        { 'timestamp' => row['timestamp'], 'reason' => row['excluded'] }
      end

      def comparisons_for(page, captures)
        usable_rows(page.name, captures).each_cons(2).map { |left, right| comparison(page, left, right) }
      end

      def usable_rows(page_name, captures)
        captures.select { |row| usable_row?(page_name, row) }.sort_by { |row| row['timestamp'] }
      end

      def usable_row?(page_name, row)
        row['excluded'].nil? && row['status'] == 200 && html_ready?(page_name, row)
      end

      def html_ready?(page_name, row)
        File.file?(@store.html_path(page_name, row['timestamp']))
      end

      def comparison(page, left, right)
        report = detect(page, left, right)
        endpoints(left, right).merge(report_fields(report))
      end

      def detect(page, left, right)
        Detector.new(page.selector_set).compare(read_pair(page.name, left), read_pair(page.name, right))
      end

      def read_pair(page_name, row)
        @store.read_html(page_name, row['timestamp'])
      end

      def endpoints(left, right)
        { 'baseline_timestamp' => left['timestamp'], 'new_timestamp' => right['timestamp'] }
      end

      def report_fields(report)
        {
          'verdict' => report.verdict,
          'page_changed' => report.page_changed?,
          'selectors' => report.results.map { |result| selector_row(result) },
          'diff_summary' => PlainText.render(report)
        }
      end

      def selector_row(result)
        row = {
          'name' => result.name,
          'status' => result.status,
          'baseline_count' => result.baseline_count,
          'new_count' => result.new_count
        }
        row['detail'] = result.detail unless result.detail.nil?
        row
      end
    end
  end
end
