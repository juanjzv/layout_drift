# frozen_string_literal: true

module LayoutDrift
  # Parses an HTML string with `:nokolexbor` or `:nokogiri`.
  module Parsers
    CALLS = {
      nokolexbor: ->(html) { Nokolexbor::HTML(html) },
      nokogiri: ->(html) { parse_nokogiri(html) }
    }.freeze

    module_function

    def fetch(parser)
      call = CALLS[parser]
      raise Error, "unknown parser #{parser.inspect}" unless call

      call
    end

    def document(html, parser)
      fetch(parser).call(html)
    end

    def parse_nokogiri(html)
      require 'nokogiri'
      Nokogiri::HTML5(html)
    end
    private_class_method :parse_nokogiri
  end
end
