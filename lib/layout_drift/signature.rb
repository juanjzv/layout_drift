# frozen_string_literal: true

module LayoutDrift
  # Tag counts, id values, and maximum element depth for an HTML string.
  module Signature
    module_function

    # @param html [String]
    # @param parser [Symbol] `:nokolexbor` (default) or `:nokogiri`
    # @return [Hash] `"tags"`, `"ids"`, and `"depth"`
    # @raise [LayoutDrift::Error] if `parser` is not a known name
    def compute(html, parser: :nokolexbor)
      tags = {}
      ids = []
      depth = 0
      each_element(Parsers.document(html, parser), 0) do |element, level|
        tags[element.name] = tags.fetch(element.name, 0) + 1
        id = element['id']
        ids << id unless id.nil? || id.empty?
        depth = level if level > depth
      end
      { 'tags' => tags, 'ids' => ids.uniq.sort, 'depth' => depth }
    end

    # @param old_signature [Hash]
    # @param new_signature [Hash]
    # @return [Hash] empty when the signatures match
    def diff(old_signature, new_signature)
      result = {}
      tags = tag_changes(old_signature.fetch('tags'), new_signature.fetch('tags'))
      result['tags'] = tags unless tags.empty?
      ids = id_changes(old_signature.fetch('ids'), new_signature.fetch('ids'))
      result['ids'] = ids unless ids.empty?
      delta = new_signature.fetch('depth') - old_signature.fetch('depth')
      result['depth'] = delta unless delta.zero?
      result
    end

    def each_element(node, depth, &block)
      node.element_children.each do |element|
        yield element, depth + 1
        each_element(element, depth + 1, &block)
      end
    end

    def tag_changes(old_tags, new_tags)
      groups = { 'added' => {}, 'removed' => {}, 'changed' => {} }
      (old_tags.keys | new_tags.keys).each do |name|
        file_tag(groups, name, old_tags[name], new_tags[name])
      end
      pack(groups)
    end

    def file_tag(groups, name, old_count, new_count)
      if old_count.nil?
        groups['added'][name] = new_count
      elsif new_count.nil?
        groups['removed'][name] = old_count
      elsif old_count != new_count
        groups['changed'][name] = { 'from' => old_count, 'to' => new_count }
      end
    end

    def id_changes(old_ids, new_ids)
      pack('added' => new_ids - old_ids, 'removed' => old_ids - new_ids)
    end

    def pack(groups)
      groups.reject { |_key, value| value.empty? }
    end
    private_class_method :each_element, :tag_changes, :file_tag, :id_changes, :pack
  end
end
