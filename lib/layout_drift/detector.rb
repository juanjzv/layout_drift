# frozen_string_literal: true

module LayoutDrift
  # One selector's match counts and status.
  #
  # @!attribute name
  #   @return [String]
  # @!attribute status
  #   @return [String] `ok`, `missing`, `unexpected`, `count_changed`, or `content_changed`
  # @!attribute baseline_count
  #   @return [Integer]
  # @!attribute new_count
  #   @return [Integer]
  # @!attribute detail
  #   @return [String, nil] why an expectation failed, or nil
  SelectorResult = Struct.new(
    :name, :status, :baseline_count, :new_count, :detail,
    keyword_init: true
  )

  # Page structure and selector results for one comparison.
  class Report
    # @return [Array<LayoutDrift::SelectorResult>]
    attr_reader :results

    # @return [Hash] structural diff, empty when the signatures match
    attr_reader :diff

    # @param results [Array<LayoutDrift::SelectorResult>]
    # @param diff [Hash]
    def initialize(results, diff)
      @results = results
      @diff = diff
    end

    # @return [Array<String>]
    BROKEN_STATUSES = %w[missing unexpected].freeze

    # @return [Array<String>]
    CHANGED_STATUSES = %w[count_changed content_changed].freeze

    # @return [Boolean]
    def page_changed?
      !diff.empty?
    end

    # @return [Array<LayoutDrift::SelectorResult>]
    def broken
      results.select { |result| BROKEN_STATUSES.include?(result.status) }
    end

    # @return [Array<LayoutDrift::SelectorResult>]
    def changed
      results.select { |result| CHANGED_STATUSES.include?(result.status) }
    end

    # @return [String]
    def verdict
      return calm_verdict if broken.empty? && changed.empty?

      "#{verdict_prefix}, #{change_list}"
    end

    private

    def calm_verdict
      page_changed? ? 'page changed, selectors still match' : 'layout unchanged'
    end

    def verdict_prefix
      page_changed? ? 'page changed' : 'layout unchanged'
    end

    def change_list
      [count_clause(broken.length, 'broke'), count_clause(changed.length, 'changed')].compact.join(', ')
    end

    def count_clause(count, verb)
      return if count.zero?

      "#{count} #{count == 1 ? 'selector' : 'selectors'} #{verb}"
    end
  end

  # Compares a baseline page with a new page for one selector set.
  #
  # @example Compare two pages with the default parser
  #   set = LayoutDrift::SelectorSet.new(name: 'example')
  #   set.selectors.build(name: 'title', kind: 'css', query: 'h1')
  #   report = LayoutDrift::Detector.new(set).compare('<h1>Ruby</h1>', '<h1>Ruby</h1>')
  #   report.verdict
  class Detector
    # @param selector_set [LayoutDrift::SelectorSet]
    # @param parser [Symbol] `:nokolexbor` (default) or `:nokogiri`
    # @raise [LayoutDrift::Error] if `parser` is not a known name
    def initialize(selector_set, parser: :nokolexbor)
      raise Error, "unknown parser #{parser.inspect}" unless Parsers::NAMES.include?(parser)

      @selector_set = selector_set
      @parser = parser
    end

    # @param baseline_html [String]
    # @param new_html [String]
    # @return [LayoutDrift::Report]
    # @raise [LayoutDrift::Error] if a selector kind is unknown, an XPath does not return nodes,
    #   or a pattern match times out
    # @raise [Nokolexbor::XPath::SyntaxError] if the Nokolexbor backend rejects the XPath
    # @raise [Nokogiri::XML::XPath::SyntaxError] if the Nokogiri backend rejects the XPath
    def compare(baseline_html, new_html)
      baseline = Parsers.document(baseline_html, @parser)
      current = Parsers.document(new_html, @parser)
      results = @selector_set.selectors.map { |selector| evaluate(selector, baseline, current) }
      Report.new(results, Signature.diff(
                            Signature.compute(baseline_html, parser: @parser),
                            Signature.compute(new_html, parser: @parser)
                          ))
    end

    def evaluate(selector, baseline, current)
      before_nodes = nodes(baseline, selector)
      after_nodes = nodes(current, selector)
      SelectorResult.new(**result_fields(selector, before_nodes, after_nodes))
    end
    private :evaluate

    def result_fields(selector, before_nodes, after_nodes)
      before_texts = texts(before_nodes)
      after_texts = texts(after_nodes)
      status, detail = Classifier.call(
        selector, before_nodes.length, after_nodes.length, before_texts == after_texts, after_texts
      )
      {
        name: selector.name, status: status, detail: detail,
        baseline_count: before_nodes.length, new_count: after_nodes.length
      }
    end
    private :result_fields

    def nodes(document, selector)
      case selector.kind
      when 'css' then document.css(selector.query)
      when 'xpath' then xpath_nodes(document, selector.query)
      else raise Error, "unknown selector kind #{selector.kind}"
      end
    end
    private :nodes

    # Nokolexbor 0.8 evaluates node-set XPath on the Wikipedia fixtures.
    # //h2, predicates, attributes, unions, and following-sibling matched
    # Nokogiri's counts. string() aborts the process, so this method does
    # not retry a query with Nokogiri. count() and boolean() are rejected
    # because a selector needs nodes. A string result aborts the process, so a
    # top-level call to one of these functions is rejected before it runs.

    STRING_FUNCTIONS = %w[
      string concat substring substring-before substring-after normalize-space
      translate name local-name namespace-uri
    ].freeze

    def xpath_nodes(document, query)
      reject_string_xpath(query)
      result = document.xpath(query)
      return result if result.is_a?(Nokolexbor::NodeSet)
      return result if result.is_a?(Nokogiri::XML::NodeSet)

      raise Error, 'xpath must return nodes'
    end

    def reject_string_xpath(query)
      expression = query.strip
      expression = expression[1..-2].strip while expression.start_with?('(') && expression.end_with?(')')
      return unless expression.match?(/\A(#{STRING_FUNCTIONS.join('|')})\s*\(/)

      raise Error, "xpath must return nodes: #{query}"
    end
    private :xpath_nodes, :reject_string_xpath

    def texts(nodes)
      nodes.map { |node| node.text.to_s.gsub(/\s+/, ' ').strip }
    end
    private :texts
  end
end
