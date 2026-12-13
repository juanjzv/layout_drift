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
      raise Error, "selector #{name} needs one css or xpath query" unless spec.size == 1

      kind, query = spec.first
      selector = set.selectors.build(name: name.to_s, kind: kind.to_s, query: query.to_s)
      return if selector.valid?

      raise Error, selector.errors.full_messages.join(', ')
    end
    private_class_method :add_selector
  end
end
