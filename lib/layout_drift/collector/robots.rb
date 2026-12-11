# frozen_string_literal: true

module LayoutDrift
  # Fetches public pages and stores layout snapshots.
  module Collector
    # Allow and disallow rules read from a robots.txt body.
    class Robots
      # Reads the group for `token`, or the `*` group when there is none.
      # A blank line does not end a group.
      #
      # @param body [String] robots.txt text
      # @param token [String] the user agent name to match
      # @return [Robots]
      def self.parse(body, token: 'layout_drift-collector')
        chosen = choose(group_records(body), token)
        new(chosen.flat_map { |group| group[:rules] }, crawl_delay_for(chosen))
      end

      # @return [Robots] rules that allow every path
      def self.allow_all = new([], 0.0)

      # @return [Robots] rules that disallow every path
      def self.disallow_all = new([{ allow: false, pattern: '*' }], 0.0)

      def initialize(rules, crawl_delay)
        @rules = rules
        @crawl_delay = crawl_delay.to_f
      end

      attr_reader :crawl_delay

      def allowed?(path)
        matched = @rules.select { |rule| rule_matches?(rule[:pattern], path) }
        return true if matched.empty?

        best = matched.group_by { |rule| rule[:pattern].length }.max.last
        best.any? { |rule| rule[:allow] }
      end

      def self.choose(groups, token)
        specific = groups.select { |group| agent_match?(group, token) }
        return specific unless specific.empty?

        groups.select { |group| agent_match?(group, '*') }
      end

      def self.crawl_delay_for(groups) = groups.filter_map { |group| group[:delay] }.max || 0.0

      def self.group_records(body)
        groups = []
        current = blank_group
        body.to_s.each_line { |raw| current = consume_line(groups, current, raw) }
        groups << current if group_started?(current)
        groups
      end

      def self.consume_line(groups, current, raw)
        line = strip_comment(raw).strip
        return current if line.empty?

        take_directive(groups, current, line)
      end

      def self.take_directive(groups, current, line)
        name, value = split_directive(line)
        return current unless name
        return add_agent(groups, current, value) if name == 'user-agent'

        store_directive(current, name, value)
        current
      end

      def self.add_agent(groups, current, value)
        if rules_started?(current)
          groups << current
          current = blank_group
        end
        current[:agents] << value
        current
      end

      def self.store_directive(group, name, value)
        case name
        when 'allow' then group[:rules] << { allow: true, pattern: value }
        when 'disallow' then group[:rules] << { allow: false, pattern: value }
        when 'crawl-delay' then store_delay(group, value)
        end
      end

      def self.store_delay(group, value)
        delay = Float(value, exception: false)
        return if delay.nil?

        group[:delay] = [group[:delay], delay].compact.max
      end

      def self.split_directive(line)
        name, value = line.split(':', 2)
        return if value.nil?

        [name.strip.downcase, value.strip]
      end

      def self.strip_comment(line) = line.split('#', 2).first.to_s
      def self.blank_group = { agents: [], rules: [], delay: nil }
      def self.rules_started?(group) = group[:rules].any? || !group[:delay].nil?
      def self.group_started?(group) = group[:agents].any? || rules_started?(group)
      def self.agent_match?(group, token) = group[:agents].any? { |agent| agent.casecmp?(token) }

      def rule_matches?(pattern, path)
        return false if pattern.empty?

        anchored = pattern.end_with?('$')
        body = anchored ? pattern.chop : pattern
        Regexp.new("\\A#{glob_to_regex(body)}#{'\\z' if anchored}").match?(path)
      end
      private :rule_matches?

      def glob_to_regex(text) = text.split('*', -1).map { |part| Regexp.escape(part) }.join('.*')
      private :glob_to_regex

      private_class_method :choose, :crawl_delay_for, :group_records, :consume_line,
                           :take_directive, :add_agent, :store_directive,
                           :store_delay, :split_directive, :strip_comment, :blank_group,
                           :group_started?, :rules_started?, :agent_match?
    end
  end
end
