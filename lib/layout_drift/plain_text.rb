# frozen_string_literal: true

module LayoutDrift
  # Plain-text form of a comparison report.
  module PlainText
    # Maximum names printed under one diff heading.
    LIST_LIMIT = 8

    module_function

    # @param report [LayoutDrift::Report]
    # @return [String]
    def render(report)
      lines = [report.verdict, '']
      report.results.each { |result| lines << result_line(result) }
      lines << ''
      lines.concat(structure_lines(report.diff))
      lines.join("\n")
    end

    def result_line(result)
      counts = "#{result.baseline_count} -> #{result.new_count}"
      line = "#{result.name.ljust(28)} #{result.status.ljust(16)} #{counts}"
      result.detail.nil? ? line : "#{line}  #{result.detail}"
    end

    def structure_lines(diff)
      return ['structure identical'] if diff.empty?

      tag_lines(diff.fetch('tags', {})) + id_lines(diff.fetch('ids', {})) + depth_line(diff)
    end

    def tag_lines(tags)
      count_lines('tags added', tags['added']) +
        count_lines('tags removed', tags['removed']) +
        change_lines(tags['changed'])
    end

    def id_lines(ids)
      name_lines('ids added', ids['added']) + name_lines('ids removed', ids['removed'])
    end

    def count_lines(label, counts)
      return [] if counts.nil?

      limited_lines(label, counts.keys.sort) { |name| "  #{name} #{counts[name]}" }
    end

    def change_lines(changes)
      return [] if changes.nil?

      limited_lines('tags changed', changes.keys.sort) do |name|
        "  #{name} #{changes[name]['from']} -> #{changes[name]['to']}"
      end
    end

    def name_lines(label, names)
      return [] if names.nil?

      limited_lines(label, names) { |name| "  #{name}" }
    end

    def limited_lines(label, names, &)
      shown = names.first(LIST_LIMIT).map(&)
      extra = names.length - LIST_LIMIT
      shown << "  (#{extra} more)" if extra.positive?
      [label, *shown]
    end

    def depth_line(diff)
      return [] unless diff.key?('depth')

      delta = diff['depth']
      sign = delta.negative? ? '' : '+'
      ["depth #{sign}#{delta}"]
    end
    private_class_method :result_line, :structure_lines, :tag_lines, :id_lines,
                         :count_lines, :change_lines, :name_lines, :limited_lines, :depth_line
  end
end
