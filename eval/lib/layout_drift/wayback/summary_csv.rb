# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Comparison rows for one evaluation run.
    class SummaryCsv
      # `changed_selector_count` is the number of changed selectors.
      # @return [Array<String>]
      HEADER = %w[
        page baseline_timestamp new_timestamp verdict page_changed broken_count changed_selector_count
      ].freeze

      # @param path [String]
      # @param payloads [Array<Hash>]
      # @return [void]
      def self.write(path, payloads)
        Files.write(path, new(payloads).render)
      end

      # @param payloads [Array<Hash>]
      def initialize(payloads)
        @payloads = payloads
      end
      private_class_method :new

      # @return [String]
      def render
        lines = [line(HEADER)]
        @payloads.each { |payload| lines.concat(body(payload)) }
        lines.join
      end

      private

      def body(payload)
        payload['comparisons'].map { |row| line(row_fields(payload, row)) }
      end

      def line(fields)
        "#{fields.map { |field| cell(field) }.join(',')}\n"
      end

      def cell(field)
        text = field.to_s
        return text unless text.match?(/[",\n\r]/)

        %("#{text.gsub('"', '""')}")
      end

      def row_fields(payload, row)
        [
          payload['page'], row['baseline_timestamp'], row['new_timestamp'],
          row['verdict'], row['page_changed'], status_count(row, Report::BROKEN_STATUSES),
          status_count(row, Report::CHANGED_STATUSES)
        ]
      end

      def status_count(row, statuses)
        row['selectors'].count { |selector| statuses.include?(selector['status']) }
      end
    end
  end
end
