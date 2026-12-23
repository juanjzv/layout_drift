# frozen_string_literal: true

module LayoutDrift
  # One CSS or XPath query stored on a selector set.
  #
  # A pattern is matched against each match's normalized text.
  #
  # @!attribute name
  #   @return [String]
  # @!attribute kind
  #   @return [String] `css` or `xpath`
  # @!attribute query
  #   @return [String]
  # @!attribute min
  #   @return [Integer, nil] fewest matches allowed on the new page, or nil
  # @!attribute max
  #   @return [Integer, nil] most matches allowed on the new page, or nil
  # @!attribute pattern
  #   @return [String, nil] text each match must fit, or nil
  class Selector
    include Mongoid::Document

    # Allowed values for {#kind}.
    # @return [Array<String>]
    KINDS = %w[css xpath].freeze

    field :name, type: String
    field :kind, type: String
    field :query, type: String
    field :min, type: Integer
    field :max, type: Integer
    field :pattern, type: String

    embedded_in :selector_set, class_name: 'LayoutDrift::SelectorSet'

    validates :name, presence: true
    validates :kind, inclusion: { in: KINDS }
    validates :query, presence: true

    # @param source [String]
    # @return [Regexp]
    # @raise [RegexpError] when `source` is not a valid regexp
    def self.compile_pattern(source)
      Regexp.new("\\A#{Regexp.new(source)}\\z", timeout: 1.0)
    end

    # @return [Regexp, nil]
    # @raise [RegexpError] when {#pattern} is not a valid regexp
    def compiled_pattern
      return @compiled_pattern if defined?(@compiled_pattern)

      @compiled_pattern = pattern.nil? ? nil : self.class.compile_pattern(pattern)
    end
  end
end
