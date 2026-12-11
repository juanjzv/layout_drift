# frozen_string_literal: true

module LayoutDrift
  # Parses an HTML string with `:nokolexbor` or `:nokogiri`.
  # @api private
  module Parsers
    # Parse callables keyed by parser name.
    # @api private
    # @return [Hash{Symbol => Proc}]
    CALLS = {
      nokolexbor: ->(html) { Nokolexbor::HTML(html) },
      nokogiri: ->(html) { parse_nokogiri(html) }
    }.freeze

    module_function

    # @param parser [Symbol]
    # @return [Proc]
    # @raise [LayoutDrift::Error] if `parser` is not a known name
    # @api private
    def fetch(parser)
      call = CALLS[parser]
      raise Error, "unknown parser #{parser.inspect}" unless call

      call
    end

    # @param html [String]
    # @param parser [Symbol] `:nokolexbor` or `:nokogiri`
    # @return [Object] document from the selected parser
    # @raise [LayoutDrift::Error] if `parser` is not a known name
    # @api private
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
