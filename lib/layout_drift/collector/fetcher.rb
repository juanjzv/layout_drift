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
        return stop(mode, "HTTP #{code}") unless nxt.is_a?(URI::HTTP)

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

      Outcome = Struct.new(:kind, :html, :reason, keyword_init: true)
      USER_AGENT = "layout_drift-collector/#{LayoutDrift::VERSION} (+https://github.com/juanjzv/layout_drift)".freeze
      BODY_CAP = 5 * 1024 * 1024
      OPEN_TIMEOUT = 10
      READ_TIMEOUT = 20
      MIN_GAP = 3
      MAX_SLEEP = 60
      ATTEMPTS = 4
      BACKOFF = [5, 15, 45].freeze
      REDIRECT = [301, 302, 303, 307, 308].freeze
      NETWORK = [
        Timeout::Error, SocketError, SystemCallError, IOError, EOFError,
        Net::ProtocolError, OpenSSL::SSL::SSLError, Zlib::Error
      ].freeze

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

      def get(uri, agent)
        connection = Net::HTTP.new(uri.host, uri.port)
        configure(connection, uri)
        connection.start { read_response(connection, uri, agent) }
      end

      def configure(connection, uri)
        connection.use_ssl = uri.scheme == 'https'
        connection.open_timeout = Fetcher::OPEN_TIMEOUT
        connection.read_timeout = Fetcher::READ_TIMEOUT
        connection.max_retries = 0
      end

      def read_response(connection, uri, agent)
        request = Net::HTTP::Get.new(uri)
        request['User-Agent'] = agent
        connection.request(request) { |response| return response_parts(response) }
      end

      def response_parts(response)
        [
          response.code.to_i, body_of(response), response['location'],
          response['content-type'], response['retry-after']
        ]
      end

      def body_of(response)
        length = response['content-length']
        return discard(response) if length && length.to_i > Fetcher::BODY_CAP

        read_chunks(response)
      rescue IOError
        cached_body(response)
      end

      def read_chunks(response)
        size = 0
        chunks = []
        response.read_body do |chunk|
          size += chunk.bytesize
          return discard(response) if size > Fetcher::BODY_CAP

          chunks << chunk
        end
        chunks.join
      end

      def cached_body(response)
        text = response.body.to_s
        text.bytesize > Fetcher::BODY_CAP ? :too_large : text
      end

      def discard(response)
        # Net::HTTP reads the rest of the body after the request block unless @read is set.
        socket = response.instance_variable_get(:@socket)
        response.instance_variable_set(:@read, true)
        response.body = nil
        socket.close if socket.respond_to?(:close)
        :too_large
      end
    end
  end
end
