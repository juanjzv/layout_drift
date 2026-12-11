# frozen_string_literal: true

module LayoutDrift
  # One CSS or XPath query stored on a selector set.
  #
  # @!attribute name
  #   @return [String]
  # @!attribute kind
  #   @return [String] `css` or `xpath`
  # @!attribute query
  #   @return [String]
  class Selector
    include Mongoid::Document

    # Allowed values for {#kind}.
    # @return [Array<String>]
    KINDS = %w[css xpath].freeze

    field :name, type: String
    field :kind, type: String
    field :query, type: String

    embedded_in :selector_set, class_name: 'LayoutDrift::SelectorSet'

    validates :name, presence: true
    validates :kind, inclusion: { in: KINDS }
    validates :query, presence: true
  end
end
