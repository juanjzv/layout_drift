# frozen_string_literal: true

module LayoutDrift
  # One captured page and the signature computed from its HTML.
  class Snapshot
    include Mongoid::Document

    field :url, type: String
    field :captured_at, type: Time
    field :html, type: String
    field :signature, type: Hash

    def self.capture(url:, html:, captured_at: Time.now)
      new(url: url, html: html, captured_at: captured_at, signature: Signature.compute(html))
    end
  end
end
