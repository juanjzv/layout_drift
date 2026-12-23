# frozen_string_literal: true

require 'fileutils'
require 'json'

module LayoutDrift
  module Wayback
    # Writes comparison files from saved captures. It does not fetch pages.
    class Evaluation
      # @param pages_dir [String]
      # @param capture_dir [String]
      # @param results_dir [String]
      # @param output [#puts]
      # @return [void]
      def self.run(pages_dir, capture_dir, results_dir, output: $stdout)
        new(pages_dir, capture_dir, results_dir, output).run
      end

      def initialize(pages_dir, capture_dir, results_dir, output)
        @pages = Collector::Pages.load(pages_dir)
        @store = Store.new(capture_dir)
        @pairs = Pairs.new(@store)
        @results = results_dir
        @output = output
      end

      # @return [void]
      def run
        FileUtils.mkdir_p(@results)
        written = @pages.map { |page| write_page(page) }
        write_summary(written)
        write_csv(written)
      end

      private

      def write_page(page)
        payload = page_payload(page, manifest_for(page))
        Files.write(json_path(page.name), "#{JSON.pretty_generate(payload)}\n")
        @output.puts("#{page.name}: #{payload['comparisons'].length} comparisons")
        payload
      end

      def json_path(name)
        File.join(@results, "#{name}.json")
      end

      def manifest_for(page)
        @store.read_manifest(page.name) || empty_manifest
      end

      def empty_manifest
        { 'weeks' => Calendar.weeks, 'gaps' => Calendar.weeks, 'captures_found' => 0, 'captures' => [] }
      end

      def page_payload(page, manifest)
        @pairs.payload(page, manifest)
      end

      def write_summary(payloads)
        body = {
          'from' => Calendar::STAMP_FROM,
          'to' => Calendar::STAMP_TO,
          'weeks_in_window' => Calendar.weeks.length,
          'pages' => payloads.map { |payload| summary_page(payload) }
        }
        Files.write(File.join(@results, 'summary.json'), "#{JSON.pretty_generate(body)}\n")
      end

      def summary_page(payload)
        accounting(payload).merge(comparison_counts(payload['comparisons']))
      end

      def accounting(payload)
        {
          'page' => payload['page'],
          'url' => payload['url'],
          'weeks_in_window' => payload['weeks_in_window'],
          'captures_found' => payload['captures_found'],
          'captures_fetched' => payload['captures_fetched'],
          'gaps' => payload['gaps'].length
        }
      end

      def comparison_counts(rows)
        {
          'comparison_count' => rows.length,
          'changed_count' => rows.count { |row| row['page_changed'] },
          'broken_comparison_count' => rows.count { |row| broken?(row) },
          'changed_comparison_count' => rows.count { |row| selector_changed?(row) }
        }
      end

      def broken?(row)
        count_statuses(row, Report::BROKEN_STATUSES).positive?
      end

      def selector_changed?(row)
        count_statuses(row, Report::CHANGED_STATUSES).positive?
      end

      def count_statuses(row, statuses)
        row['selectors'].count { |selector| statuses.include?(selector['status']) }
      end

      def write_csv(payloads)
        SummaryCsv.write(File.join(@results, 'summary.csv'), payloads)
      end
    end
  end
end
