# frozen_string_literal: true

require 'nokogiri'

module LayoutDrift
  # Parses an HTML string with `:nokolexbor` or `:nokogiri`.
  # @api private
  module Parsers
    # Parser names accepted by {document}.
    # @api private
    # @return [Array<Symbol>]
    NAMES = %i[nokolexbor nokogiri].freeze

    module_function

    # @param html [String]
    # @param parser [Symbol] `:nokolexbor` or `:nokogiri`
    # @return [Object] document from the selected parser
    # @raise [LayoutDrift::Error] if `parser` is not a known name
    # @api private
    def document(html, parser)
      case parser
      when :nokolexbor then Nokolexbor::HTML(html)
      when :nokogiri then Nokogiri::HTML5(html)
      else raise Error, "unknown parser #{parser.inspect}"
      end
    end
  end
end
