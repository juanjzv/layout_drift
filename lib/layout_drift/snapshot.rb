# frozen_string_literal: true

module LayoutDrift
  # One captured page and the signature computed from its HTML.
  #
  # The signature uses the default parser, `:nokolexbor`.
  #
  # @example Capture a page
  #   LayoutDrift::Snapshot.capture(url: 'https://example.test/ruby', html: '<h1>Ruby</h1>')
  #
  # @!attribute url
  #   @return [String]
  # @!attribute captured_at
  #   @return [Time]
  # @!attribute html
  #   @return [String]
  # @!attribute signature
  #   @return [Hash]
  class Snapshot
    include Mongoid::Document

    field :url, type: String
    field :captured_at, type: Time
    field :html, type: String
    field :signature, type: Hash
    field :page, type: String
    field :selector_results, type: Array
    field :verdict, type: String

    index({ url: 1, captured_at: -1 })

    # @param url [String]
    # @param html [String]
    # @param captured_at [Time]
    # @return [LayoutDrift::Snapshot]
    def self.capture(url:, html:, captured_at: Time.now)
      new(url: url, html: html, captured_at: captured_at, signature: Signature.compute(html))
    end
  end
end
