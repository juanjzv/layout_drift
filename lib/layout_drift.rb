# frozen_string_literal: true

require 'mongoid'
require 'nokolexbor'
require_relative 'layout_drift/version'
require_relative 'layout_drift/parsers'
require_relative 'layout_drift/selector'
require_relative 'layout_drift/selector_set'
require_relative 'layout_drift/classifier'
require_relative 'layout_drift/signature'
require_relative 'layout_drift/snapshot'
require_relative 'layout_drift/detector'
require_relative 'layout_drift/plain_text'
require_relative 'layout_drift/collector/robots'
require_relative 'layout_drift/collector/fetcher'
require_relative 'layout_drift/collector/run'
require_relative 'layout_drift/collector/pages'
require_relative 'layout_drift/cli'

# Detects when a page's layout changes and which CSS or XPath selectors broke.
module LayoutDrift
  # A bad selector file, an unknown parser, an XPath that does not return nodes,
  # or a selector pattern that timed out.
  class Error < StandardError; end
end
