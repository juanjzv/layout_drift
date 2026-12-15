# frozen_string_literal: true

require 'digest'
require 'json'

module LayoutDrift
  module Wayback
    # HTML files and captures.json under one archive directory.
    class Store
      # @param root [String]
      def initialize(root)
        @root = root
      end

      # @param page_name [String]
      # @param timestamp [String]
      # @return [Boolean] true when the file exists and matches the manifest sha256
      def fresh?(page_name, timestamp)
        path = html_path(page_name, timestamp)
        return false unless File.file?(path)

        listed = listed_sha(page_name, timestamp)
        !listed.nil? && !listed.empty? && listed == Digest::SHA256.file(path).hexdigest
      end

      # @param page_name [String]
      # @param timestamp [String]
      # @param body [String]
      # @return [void]
      def write_html(page_name, timestamp, body)
        Files.write(html_path(page_name, timestamp), body)
      end

      # @param page_name [String]
      # @param timestamp [String]
      # @return [String] file bytes tagged as UTF-8
      def read_html(page_name, timestamp)
        File.binread(html_path(page_name, timestamp)).force_encoding(Encoding::UTF_8)
      end

      # @param page_name [String]
      # @return [Hash, nil]
      def read_manifest(page_name)
        path = manifest_path(page_name)
        return unless File.file?(path)

        data = JSON.parse(File.read(path))
        data if data.is_a?(Hash)
      rescue JSON::ParserError
        nil
      end

      # @param page_name [String]
      # @param manifest [Hash]
      # @return [void]
      def write_manifest(page_name, manifest)
        Files.write(manifest_path(page_name), "#{JSON.pretty_generate(manifest)}\n")
      end

      # @param page_name [String]
      # @param timestamp [String]
      # @return [String]
      def html_path(page_name, timestamp)
        File.join(@root, page_name, "#{timestamp}.html")
      end

      # @param page_name [String]
      # @return [String]
      def manifest_path(page_name)
        File.join(@root, page_name, 'captures.json')
      end

      private

      def listed_sha(page_name, timestamp)
        entry = capture_entry(page_name, timestamp)
        entry && entry['sha256']
      end

      def capture_entry(page_name, timestamp)
        manifest = read_manifest(page_name)
        return unless manifest

        Array(manifest['captures']).find { |row| row['timestamp'] == timestamp }
      end
    end
  end
end
