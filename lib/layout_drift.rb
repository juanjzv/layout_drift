# frozen_string_literal: true

require 'mongoid'
require 'nokolexbor'
require_relative 'layout_drift/version'
require_relative 'layout_drift/selector'
require_relative 'layout_drift/selector_set'
require_relative 'layout_drift/signature'
require_relative 'layout_drift/snapshot'

module LayoutDrift
  class Error < StandardError; end
end
