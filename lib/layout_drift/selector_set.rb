# frozen_string_literal: true

require 'yaml'

module LayoutDrift
  # Named selectors. An unsaved set needs no MongoDB client.
  #
  # @!attribute name
  #   @return [String]
  # @!attribute selectors
  #   @return [Array<LayoutDrift::Selector>]
  class SelectorSet
    include Mongoid::Document

    # Keys a selector mapping may contain beside its one query.
    # @return [Array<String>]
    EXPECTATION_KEYS = %w[min max pattern].freeze

    field :name, type: String

    embeds_many :selectors, class_name: 'LayoutDrift::Selector'

    # @param path [String] YAML file with `name` and `selectors`
    # @return [SelectorSet]
    # @raise [LayoutDrift::Error] when the file is not a valid selector set
    def self.from_file(path)
      from_hash(YAML.safe_load_file(path))
    end

    # @param data [Hash] parsed YAML with `name` and `selectors`
    # @return [SelectorSet]
    # @raise [LayoutDrift::Error] when the data is not a valid selector set
    def self.from_hash(data)
      raise Error, 'selectors file must be a mapping' unless data.is_a?(Hash)

      set = new(name: data.fetch('name'))
      selectors = data.fetch('selectors')
      raise Error, 'selectors must be a mapping' unless selectors.is_a?(Hash)

      selectors.each { |name, spec| add_selector(set, name, spec) }
      set
    rescue KeyError
      raise Error, 'selectors file needs name and selectors'
    end

    def self.add_selector(set, name, spec)
      raise Error, "selector #{name} must be a mapping" unless spec.is_a?(Hash)

      selector = set.selectors.build(selector_fields(name, spec.transform_keys(&:to_s)))
      return if selector.valid?

      raise Error, selector.errors.full_messages.join(', ')
    end
    private_class_method :add_selector

    def self.selector_fields(name, spec)
      reject_unknown(name, spec)
      kind, query = query_pair(name, spec)
      min, max = bounds(name, spec)
      { name: name.to_s, kind: kind, query: query.to_s, min: min, max: max, pattern: pattern_source(name, spec) }
    end
    private_class_method :selector_fields

    def self.reject_unknown(name, spec)
      allowed = Selector::KINDS + EXPECTATION_KEYS
      unknown = spec.keys - allowed
      return if unknown.empty?

      raise Error, "selector #{name} has unknown key #{unknown.first}"
    end
    private_class_method :reject_unknown

    def self.query_pair(name, spec)
      queries = spec.slice(*Selector::KINDS)
      raise Error, "selector #{name} needs one css or xpath query" unless queries.size == 1

      queries.first
    end
    private_class_method :query_pair

    def self.bounds(name, spec)
      min = bound(name, 'min', spec)
      max = bound(name, 'max', spec)
      check_bounds(name, min, max)
      [min, max]
    end
    private_class_method :bounds

    def self.bound(name, key, spec)
      return nil unless spec.key?(key)

      value = spec[key]
      return value if value.is_a?(Integer) && value >= 0

      raise Error, "selector #{name} #{key} is not a whole number >= 0"
    end
    private_class_method :bound

    def self.check_bounds(name, min, max)
      return if min.nil? || max.nil? || min <= max

      raise Error, "selector #{name} min is greater than max"
    end
    private_class_method :check_bounds

    def self.pattern_source(name, spec)
      return nil unless spec.key?('pattern')

      value = spec['pattern']
      raise Error, "selector #{name} pattern is not a string" unless value.is_a?(String)

      Selector.compile_pattern(value)
      value
    rescue RegexpError
      raise Error, "selector #{name} pattern is not a valid regex"
    end
    private_class_method :pattern_source
  end
end
