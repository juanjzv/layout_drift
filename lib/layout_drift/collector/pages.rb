# frozen_string_literal: true

require 'uri'
require 'yaml'

module LayoutDrift
  module Collector
    # Page list loaded from a directory of YAML files.
    class Pages
      def self.load(dir)
        raise Error, 'pages directory not found' unless File.directory?(dir)

        Dir.children(dir).sort.select { |name| name.end_with?('.yml') }.map do |name|
          load_file(File.join(dir, name))
        end
      end

      def self.load_file(path)
        data = YAML.safe_load_file(path)
        url = data.is_a?(Hash) ? data['url'] : nil
        raise Error, 'page url must be an https URL' unless https_url?(url)

        set = SelectorSet.from_hash(data)
        Page.new(name: set.name, url: url, selector_set: set)
      end

      def self.https_url?(url)
        return false unless url.is_a?(String) && url.start_with?('https://')

        uri = URI.parse(url)
        uri.is_a?(URI::HTTPS) && !uri.host.nil? && !uri.host.empty?
      rescue URI::InvalidURIError
        false
      end
      private_class_method :load_file, :https_url?
    end
  end
end
