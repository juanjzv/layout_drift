# frozen_string_literal: true

require 'fileutils'
require 'json'

module LayoutDrift
  module Wayback
    # Writes comparison files from saved captures. It does not fetch pages.
    class Evaluation
      # Header row for the comparison table.
      CSV_HEADER = %w[page baseline_timestamp new_timestamp verdict page_changed broken_count].freeze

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
          'broken_comparison_count' => rows.count { |row| broken?(row) }
        }
      end

      def broken?(row)
        row['selectors'].any? { |selector| selector['status'] != 'ok' }
      end

      def write_csv(payloads)
        Files.write(File.join(@results, 'summary.csv'), csv_text(payloads))
      end

      def csv_text(payloads)
        lines = [csv_line(CSV_HEADER)]
        payloads.each { |payload| lines.concat(csv_body(payload)) }
        lines.join
      end

      def csv_body(payload)
        payload['comparisons'].map { |row| csv_line(csv_row(payload, row)) }
      end

      def csv_line(fields)
        "#{fields.map { |field| csv_field(field) }.join(',')}\n"
      end

      def csv_field(field)
        text = field.to_s
        return text unless text.match?(/[",\n\r]/)

        %("#{text.gsub('"', '""')}")
      end

      def csv_row(payload, row)
        [
          payload['page'], row['baseline_timestamp'], row['new_timestamp'],
          row['verdict'], row['page_changed'], broken_count(row)
        ]
      end

      def broken_count(row)
        row['selectors'].count { |selector| selector['status'] != 'ok' }
      end
    end
  end
end
