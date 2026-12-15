# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Serial GETs to the archive, with the collector gap and retry rules.
    class Transport
      # @param sleeper [#call] called with the seconds to wait
      # @param clock [#call] returns a monotonic time in seconds
      # @param agent [String] User-Agent header
      def initialize(sleeper:, clock:, agent:)
        @sleeper = sleeper
        @clock = clock
        @agent = agent
        @last = nil
      end

      # @param uri [URI]
      # @return [Array, Symbol] the {Collector::Http.get} result, or `:network`
      def get(uri)
        result = :network
        Collector::Fetcher::ATTEMPTS.times do |index|
          result = once(uri)
          return result unless retry?(result)
          break if last_try?(index)

          pause(index, result)
        end
        result
      end

      private

      def pause(index, result)
        sleep_for([gap_remaining, retry_delay(index, result)].max)
      end

      def once(uri)
        wait_gap
        @last = @clock.call
        Collector::Http.get(uri, @agent)
      rescue *Collector::Fetcher::NETWORK
        :network
      end

      def retry?(result)
        code = response_status(result).to_i
        code == 429 || server_error?(code)
      end

      def server_error?(code)
        code >= 500 && code < 600
      end

      def response_status(result)
        result.is_a?(Array) ? result[0].to_i : nil
      end

      def last_try?(index)
        index == Collector::Fetcher::ATTEMPTS - 1
      end

      def wait_gap
        remaining = gap_remaining
        sleep_for(remaining) if remaining.positive?
      end

      def gap_remaining
        return 0.0 unless @last

        Collector::Fetcher::MIN_GAP - (@clock.call - @last)
      end

      def retry_delay(index, result)
        numeric_retry_after(result) || Collector::Fetcher::BACKOFF.fetch(index)
      end

      def numeric_retry_after(result)
        text = retry_header(result)
        return unless text.match?(/\A\d+\z/)

        text.to_i
      end

      def retry_header(result)
        return '' unless result.is_a?(Array)

        result[4].to_s.strip
      end

      def sleep_for(seconds)
        capped = [seconds, Collector::Fetcher::MAX_SLEEP].min
        return if capped <= 0

        @sleeper.call(capped)
      end
    end
  end
end
