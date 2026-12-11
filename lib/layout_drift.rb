# frozen_string_literal: true

require 'mongoid'
require 'nokolexbor'
require_relative 'layout_drift/version'
require_relative 'layout_drift/parsers'
require_relative 'layout_drift/selector'
require_relative 'layout_drift/selector_set'
require_relative 'layout_drift/signature'
require_relative 'layout_drift/snapshot'
require_relative 'layout_drift/detector'
require_relative 'layout_drift/plain_text'
require_relative 'layout_drift/cli'

module LayoutDrift
  class Error < StandardError; end
end
