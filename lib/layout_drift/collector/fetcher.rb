# frozen_string_literal: true

require 'net/http'
require 'openssl'
require 'uri'
require 'zlib'

module LayoutDrift
  module Collector
    # Redirect and robots decisions for one fetch.
    module FetchFlow
      private

      def visit(uri, mode, left)
        blocked = clearance(uri, mode)
        return blocked if blocked

        deliver(uri, mode, left, attempt(uri))
      end

      def deliver(uri, mode, left, result)
        return stop(mode, 'network error') if result == :network
        return stop(mode, 'body too large') if result[1] == :too_large

        code = result[0]
        return follow_redirect(uri, mode, left, code, result[2]) if Fetcher::REDIRECT.include?(code)

        complete(mode, code, result[1], result[3])
      end

      def follow_redirect(uri, mode, left, code, location)
        return stop(mode, 'too many redirects') if left.zero?

        nxt = join_uri(uri, location)
        return stop(mode, "HTTP #{code}") unless nxt.is_a?(URI::HTTPS)

        visit(nxt, mode, left - 1)
      end

      def clearance(uri, mode)
        return if mode == :robots

        rules = robots_for(uri)
        return if rules.allowed?(request_path(uri))

        Fetcher::Outcome.new(kind: :skipped, reason: 'robots.txt')
      end

      def robots_for(uri)
        key = host_key(uri)
        return @robots[key] if @robots.key?(key)

        rules = visit(robots_uri(uri), :robots, 3)
        @delay[key] = rules.crawl_delay
        @robots[key] = rules
      end

      def complete(mode, code, body, type)
        return robots_result(code, body) if mode == :robots
        return failure("HTTP #{code}") unless code == 200
        return failure('not html') unless html_page?(type)

        Fetcher::Outcome.new(kind: :html, html: body)
      end

      def robots_result(code, body)
        return Robots.parse(body.to_s) if code == 200
        return Robots.allow_all if (400..499).cover?(code)

        Robots.disallow_all
      end

      def html_page?(type)
        type.to_s.split(';').first.to_s.strip.casecmp?('text/html')
      end

      def failure(reason)
        Fetcher::Outcome.new(kind: :failed, reason: reason)
      end

      def stop(mode, reason)
        mode == :robots ? Robots.disallow_all : failure(reason)
      end

      def request_path(uri)
        path = uri.path.to_s
        path = '/' if path.empty?
        uri.query ? "#{path}?#{uri.query}" : path
      end

      def host_key(uri)
        "#{uri.host}:#{uri.port}"
      end

      def robots_uri(uri)
        copy = uri.dup
        copy.path = '/robots.txt'
        copy.query = nil
        copy.fragment = nil
        copy
      end

      def join_uri(base, location)
        return if location.nil? || location.strip.empty?

        URI.join(base, location.strip)
      rescue URI::InvalidURIError
        nil
      end
    end

    # Fetches one page, obeying robots.txt, delays, retries, and redirects.
    class Fetcher
      include FetchFlow

      # The result of one fetch.
      #
      # `kind` is `:html`, `:skipped` or `:failed`. `html` is set for `:html`
      # and `reason` for the other two.
      #
      # @!attribute kind
      #   @return [Symbol]
      # @!attribute html
      #   @return [String, nil]
      # @!attribute reason
      #   @return [String, nil]
      Outcome = Struct.new(:kind, :html, :reason, keyword_init: true)
      # User agent sent with every request.
      USER_AGENT = "layout_drift-collector/#{LayoutDrift::VERSION} (+https://github.com/juanjzv/layout_drift)".freeze
      # Largest response body in bytes. A larger body fails the fetch.
      BODY_CAP = 5 * 1024 * 1024
      # Seconds to wait when opening a connection.
      OPEN_TIMEOUT = 10
      # Seconds to wait for each read.
      READ_TIMEOUT = 20
      # Fewest seconds between two requests to one host.
      MIN_GAP = 3
      # Longest single wait in seconds, even when Retry-After asks for more.
      MAX_SLEEP = 60
      # Requests made for one URL when the server answers 429 or 5xx.
      ATTEMPTS = 4
      # Seconds to wait before each retry when Retry-After is absent.
      BACKOFF = [5, 15, 45].freeze
      # Status codes treated as redirects.
      REDIRECT = [301, 302, 303, 307, 308].freeze
      # Errors treated as a network failure.
      NETWORK = [
        Timeout::Error, SocketError, SystemCallError, IOError, EOFError,
        Net::ProtocolError, OpenSSL::SSL::SSLError, Zlib::Error
      ].freeze

      # @param sleeper [#call] called with the seconds to wait
      # @param clock [#call] returns a monotonic time in seconds
      def initialize(
        sleeper: ->(seconds) { sleep(seconds) },
        clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
      )
        @sleeper = sleeper
        @clock = clock
        @robots = {}
        @delay = {}
        @last = {}
      end

      # Fetches a page after checking its robots.txt. A redirect is followed
      # only to an https URL, up to 3 times, and each target is checked again.
      #
      # @param url [String]
      # @return [Outcome]
      def fetch(url)
        visit(URI(url), :page, 3)
      rescue *NETWORK, URI::InvalidURIError
        failure('network error')
      end

      private

      def attempt(uri)
        result = :network
        ATTEMPTS.times do |index|
          result = execute(uri)
          return result unless retry?(result)
          break if index == ATTEMPTS - 1

          pause(uri, index, result)
        end
        result
      end

      def retry?(result)
        code = result.is_a?(Array) ? result[0] : 0
        code == 429 || (code >= 500 && code < 600)
      end

      def execute(uri)
        wait_turn(uri)
        @last[host_key(uri)] = @clock.call
        Http.get(uri, USER_AGENT)
      rescue *NETWORK
        :network
      end

      def wait_turn(uri)
        remaining = gap_left(uri)
        sleep_for(remaining) if remaining.positive?
      end

      def pause(uri, index, result)
        delay = retry_after(result) || BACKOFF.fetch(index)
        sleep_for([gap_left(uri), delay].max)
      end

      def gap_left(uri)
        last = @last[host_key(uri)]
        return 0.0 unless last

        gap_for(uri) - (@clock.call - last)
      end

      def gap_for(uri)
        [MIN_GAP, @delay[host_key(uri)].to_f].max
      end

      def sleep_for(seconds)
        capped = [seconds, MAX_SLEEP].min
        return if capped <= 0

        @sleeper.call(capped)
      end

      def retry_after(result)
        text = result[4].to_s.strip
        return unless text.match?(/\A\d+\z/)

        text.to_i
      end
    end

    # One Net::HTTP GET, including a capped body read.
    module Http
      module_function

      # Requests one URL once.
      #
      # @param uri [URI::HTTPS]
      # @param agent [String] the User-Agent header
      # @return [Array] status code, body or `:too_large`, Location,
      #   Content-Type and Retry-After
      def get(uri, agent)
        connection = Net::HTTP.new(uri.host, uri.port)
        configure(connection, uri)
        connection.start { read_response(connection, uri, agent) }
      end

      # Sets TLS, timeouts and no automatic retry on a connection.
      #
      # @param connection [Net::HTTP]
      # @param uri [URI::HTTPS]
      # @return [void]
      def configure(connection, uri)
        connection.use_ssl = uri.scheme == 'https'
        connection.open_timeout = Fetcher::OPEN_TIMEOUT
        connection.read_timeout = Fetcher::READ_TIMEOUT
        connection.max_retries = 0
      end

      # Sends the request and reads the first response.
      #
      # @param connection [Net::HTTP]
      # @param uri [URI::HTTPS]
      # @param agent [String]
      # @return [Array] see {get}
      def read_response(connection, uri, agent)
        request = Net::HTTP::Get.new(uri)
        request['User-Agent'] = agent
        connection.request(request) { |response| return response_parts(response) }
      end

      # @param response [Net::HTTPResponse]
      # @return [Array] see {get}
      def response_parts(response)
        [
          response.code.to_i, body_of(response), response['location'],
          response['content-type'], response['retry-after']
        ]
      end

      # @param response [Net::HTTPResponse]
      # @return [String, Symbol] the body, or `:too_large`
      def body_of(response)
        length = response['content-length']
        return :too_large if length && length.to_i > Fetcher::BODY_CAP

        read_chunks(response)
      end

      # Reads the body in chunks and stops once it passes the cap.
      #
      # @param response [Net::HTTPResponse]
      # @return [String, Symbol] the body, or `:too_large`
      def read_chunks(response)
        size = 0
        chunks = []
        response.read_body do |chunk|
          size += chunk.bytesize
          return :too_large if size > Fetcher::BODY_CAP

          chunks << chunk
        end
        decode(chunks.join, response)
      end

      # Turns the raw response bytes into UTF-8 text. The charset comes from
      # the Content-Type header, or UTF-8 when it is missing or unknown.
      #
      # @param body [String] the body as read, tagged ASCII-8BIT
      # @param response [Net::HTTPResponse]
      # @return [String] valid UTF-8 text
      def decode(body, response)
        charset = response.type_params['charset']
        encoding = charset ? Encoding.find(charset) : Encoding::UTF_8
        body.force_encoding(encoding).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      rescue ArgumentError
        body.force_encoding(Encoding::UTF_8).scrub
      end
    end
  end
end
