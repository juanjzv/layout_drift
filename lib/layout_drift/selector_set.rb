# frozen_string_literal: true

module LayoutDrift
  # Named selectors. An unsaved set needs no MongoDB client.
  class SelectorSet
    include Mongoid::Document

    field :name, type: String

    embeds_many :selectors, class_name: 'LayoutDrift::Selector'
  end
end
