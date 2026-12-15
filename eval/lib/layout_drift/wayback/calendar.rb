# frozen_string_literal: true

require 'date'

module LayoutDrift
  module Wayback
    # Inclusive dates and ISO week keys for the archive window.
    module Calendar
      # First day of the window.
      FROM = Date.new(2026, 9, 1)
      # Last day of the window.
      TO = Date.new(2026, 12, 10)
      # CDX `from` value for {FROM}.
      STAMP_FROM = '20260901'
      # CDX `to` value for {TO}.
      STAMP_TO = '20261210'

      # @return [Array<String>] `2026-W36` through `2026-W50`
      def self.weeks
        (FROM..TO).map { |date| week_key(date) }.uniq
      end

      # @param date [Date]
      # @return [String]
      def self.week_key(date)
        format('%<year>d-W%<week>02d', year: date.cwyear, week: date.cweek)
      end

      # @param timestamp [String]
      # @return [Date, nil] UTC date from the first eight digits
      def self.date_of(timestamp)
        text = timestamp.to_s
        return unless text.match?(/\A\d{8}/)

        Date.strptime(text[0, 8], '%Y%m%d')
      rescue Date::Error
        nil
      end

      # @param timestamp [String]
      # @return [String, nil]
      def self.week_of(timestamp)
        date = date_of(timestamp)
        week_key(date) if date
      end
    end
  end
end
