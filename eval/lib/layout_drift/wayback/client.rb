# frozen_string_literal: true

require 'json'
require 'uri'

module LayoutDrift
  module Wayback
    # CDX search and one capture fetch for a page URL.
    class Client
      # Collector agent with the eval name in place of the collector name.
      USER_AGENT = Collector::Fetcher::USER_AGENT.sub(
        'layout_drift-collector/',
        'layout_drift-eval/'
      ).freeze
      # CDX endpoint used for every page.
      CDX_URL = 'https://web.archive.org/cdx/search/cdx'
      # Parsed CDX data rows, or an error when the request failed.
      CdxResult = Struct.new(:rows, :error, keyword_init: true)
      # One capture response. `body` is nil when `error` is set.
      CaptureResult = Struct.new(:status, :body, :error, keyword_init: true)

      # @param sleeper [#call] called with the seconds to wait
      # @param clock [#call] returns a monotonic time in seconds
      def initialize(sleeper:, clock:)
        @transport = Transport.new(sleeper: sleeper, clock: clock, agent: USER_AGENT)
      end

      # @param page_url [String]
      # @return [CdxResult]
      def cdx(page_url)
        interpret_cdx(@transport.get(cdx_uri(page_url)))
      rescue URI::InvalidURIError
        cdx_failure('invalid url')
      end

      # @param wayback_url [String]
      # @return [CaptureResult]
      def capture(wayback_url)
        interpret_capture(@transport.get(URI(wayback_url)))
      rescue URI::InvalidURIError
        CaptureResult.new(status: nil, body: nil, error: 'invalid url')
      end

      private

      def cdx_uri(page_url)
        URI("#{CDX_URL}?#{URI.encode_www_form(cdx_pairs(page_url))}")
      end

      def cdx_pairs(page_url)
        base_pairs(page_url) + filter_pairs
      end

      def base_pairs(page_url)
        [
          ['url', page_url],
          %w[matchType exact],
          ['from', Calendar::STAMP_FROM],
          ['to', Calendar::STAMP_TO]
        ]
      end

      def filter_pairs
        [
          ['filter', 'statuscode:200'],
          ['filter', '!mimetype:warc/revisit'],
          ['output', 'json'],
          ['fl', 'timestamp,original,statuscode,mimetype']
        ]
      end

      def interpret_cdx(result)
        message = failure_message(result)
        return cdx_failure(message) if message

        rows_from(result[1])
      end

      def rows_from(body)
        parsed = JSON.parse(body.to_s)
        return cdx_failure('invalid cdx') unless parsed.is_a?(Array)

        CdxResult.new(rows: parsed.drop(1), error: nil)
      rescue JSON::ParserError, TypeError
        cdx_failure('invalid cdx')
      end

      def cdx_failure(message)
        CdxResult.new(rows: [], error: message)
      end

      def interpret_capture(result)
        message = failure_message(result)
        CaptureResult.new(status: response_status(result), body: message ? nil : result[1], error: message)
      end

      def failure_message(result)
        return 'network error' if result == :network
        return 'too large' if too_large?(result)
        return unless http_error?(result)

        "HTTP #{response_status(result)}"
      end

      def too_large?(result)
        result.is_a?(Array) && result[1] == :too_large
      end

      def http_error?(result)
        result.is_a?(Array) && response_status(result) != 200
      end

      def response_status(result)
        result.is_a?(Array) ? result[0].to_i : nil
      end
    end
  end
end
