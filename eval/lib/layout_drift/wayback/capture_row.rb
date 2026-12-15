# frozen_string_literal: true

require 'digest'

module LayoutDrift
  module Wayback
    # One manifest entry for a selected capture.
    class CaptureRow
      # @param item [Plan::Selected]
      # @param status [Integer, nil]
      # @param body [String, nil]
      # @param error [String, nil]
      # @return [Hash]
      def self.build(item, status, body, error)
        new(item, status, body, error).to_h
      end

      def initialize(item, status, body, error)
        @item = item
        @status = status
        @body = body
        @error = error
      end

      # @return [Hash]
      def to_h
        identity.merge(payload)
      end

      private

      def identity
        {
          'url' => @item.url,
          'timestamp' => @item.timestamp,
          'wayback_url' => @item.wayback_url,
          'week' => @item.week
        }
      end

      def payload
        {
          'status' => @status,
          'byte_size' => @body&.bytesize,
          'sha256' => digest,
          'excluded' => @error || exclusion
        }
      end

      def digest
        return unless @body

        Digest::SHA256.hexdigest(@body)
      end

      def exclusion
        return unless @body

        Usable.reason(@body)
      end
    end
  end
end
