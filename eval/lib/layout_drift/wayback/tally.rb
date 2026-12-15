# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Prints found, fetched, gap, and excluded counts for one backfill.
    class Tally
      # Stdout line for one page and for the total.
      LINE = '%<name>s: found %<found>d, fetched %<fetched>d, gaps %<gaps>d, excluded %<excluded>d'

      # @param store [Store]
      # @param page [Collector::Page]
      # @param output [#puts]
      # @return [Hash] the four counts
      def self.announce(store, page, output)
        counts = counts_for(store, page.name, store.read_manifest(page.name) || {})
        output.puts(page_line(page.name, counts))
        counts
      end

      # @param rows [Array<Hash>]
      # @return [String]
      def self.done(rows)
        page_line('done', rows.reduce(zero_counts) { |acc, row| add_counts(acc, row) })
      end

      def self.counts_for(store, page_name, manifest)
        captures = Array(manifest['captures'])
        {
          found: manifest['captures_found'].to_i,
          fetched: fetched_count(store, page_name, captures),
          gaps: Array(manifest['gaps']).length,
          excluded: captures.count { |row| row['excluded'] }
        }
      end
      private_class_method :counts_for

      def self.fetched_count(store, page_name, captures)
        captures.count { |row| File.file?(store.html_path(page_name, row['timestamp'])) }
      end
      private_class_method :fetched_count

      def self.page_line(name, counts)
        format(LINE, { name: name }.merge(counts))
      end
      private_class_method :page_line

      def self.zero_counts
        { found: 0, fetched: 0, gaps: 0, excluded: 0 }
      end
      private_class_method :zero_counts

      def self.add_counts(left, right)
        left.merge(right) { |_key, old, extra| old + extra }
      end
      private_class_method :add_counts
    end
  end
end
