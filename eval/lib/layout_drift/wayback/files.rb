# frozen_string_literal: true

require 'fileutils'

module LayoutDrift
  # Wayback Machine captures for one fixed window, and comparisons of those captures.
  module Wayback
    # Writes a file by renaming a temporary file in the same directory.
    module Files
      module_function

      # @param path [String]
      # @param bytes [String]
      # @return [void]
      def write(path, bytes)
        FileUtils.mkdir_p(File.dirname(path))
        temp = "#{path}.tmp"
        File.binwrite(temp, bytes)
        File.rename(temp, path)
      end
    end
  end
end
