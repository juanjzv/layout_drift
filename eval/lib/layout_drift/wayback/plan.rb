# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Earliest kept capture in each ISO week, and the weeks that have none.
    class Plan
      # One selected capture before its body is fetched.
      Selected = Struct.new(:url, :timestamp, :wayback_url, :week, keyword_init: true)
      # Week keys, gap keys, and selected captures in week order.
      Result = Struct.new(:weeks, :gaps, :captures, keyword_init: true)

      # @param page_url [String]
      # @param rows [Array<Array>] CDX data rows, without the header
      # @return [Result]
      def self.build(page_url, rows)
        chosen = earliest(Array(rows))
        weeks = Calendar.weeks
        Result.new(weeks: weeks, gaps: weeks - chosen.keys, captures: materialize(page_url, weeks, chosen))
      end

      def self.materialize(page_url, weeks, chosen)
        weeks.filter_map { |week| selected(page_url, chosen[week]) }
      end
      private_class_method :materialize

      def self.earliest(rows)
        rows.each_with_object({}) { |row, picked| offer(picked, accept(row)) }
      end
      private_class_method :earliest

      def self.offer(picked, item)
        return unless item

        current = picked[item[:week]]
        picked[item[:week]] = item if current.nil? || item[:timestamp] < current[:timestamp]
      end
      private_class_method :offer

      def self.accept(row)
        timestamp, status, mimetype = fields(row)
        return unless timestamp
        return unless status.to_s == '200'
        return if mimetype.to_s == 'warc/revisit'

        item_for(timestamp)
      end
      private_class_method :accept

      def self.fields(row)
        return unless row.is_a?(Array) && row.size >= 4

        [row[0], row[2], row[3]]
      end
      private_class_method :fields

      def self.item_for(timestamp)
        date = Calendar.date_of(timestamp)
        return unless covered?(date)

        { timestamp: timestamp.to_s, week: Calendar.week_key(date) }
      end
      private_class_method :item_for

      def self.covered?(date)
        date && date >= Calendar::FROM && date <= Calendar::TO
      end
      private_class_method :covered?

      def self.selected(page_url, item)
        return unless item

        Selected.new(
          url: page_url, timestamp: item[:timestamp], week: item[:week],
          wayback_url: capture_url(page_url, item[:timestamp])
        )
      end
      private_class_method :selected

      def self.capture_url(page_url, timestamp)
        "https://web.archive.org/web/#{timestamp}id_/#{page_url}"
      end
      private_class_method :capture_url
    end
  end
end
