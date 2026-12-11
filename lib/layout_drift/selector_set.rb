# frozen_string_literal: true

module LayoutDrift
  # Named selectors. An unsaved set needs no MongoDB client.
  #
  # @!attribute name
  #   @return [String]
  # @!attribute selectors
  #   @return [Array<LayoutDrift::Selector>]
  class SelectorSet
    include Mongoid::Document

    field :name, type: String

    embeds_many :selectors, class_name: 'LayoutDrift::Selector'
  end
end
