# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Reasons a 200 archive body cannot be compared.
    module Usable
      # Bodies shorter than this are not a saved page.
      MIN_BYTES = 512

      # @param body [String]
      # @return [String, nil] a short reason, or nil when the body can be compared
      def self.reason(body)
        text = body.to_s
        return 'too small' if text.bytesize < MIN_BYTES

        match(text)
      end

      def self.match(text)
        return 'archive miss' if text.include?('The Wayback Machine has not archived that URL')
        return 'archive error' if archive_error?(text)
        return 'access wall' if access_wall?(text)
        return 'captcha wall' if captcha_wall?(text)

        nil
      end
      private_class_method :match

      def self.archive_error?(text)
        text.include?('Got an HTTP') && text.include?('Wayback Machine')
      end
      private_class_method :archive_error?

      def self.access_wall?(text)
        text.include?('Attention Required') && text.include?('Cloudflare')
      end
      private_class_method :access_wall?

      def self.captcha_wall?(text)
        text.include?('g-recaptcha') || text.include?('cf-browser-verification')
      end
      private_class_method :captcha_wall?
    end
  end
end
