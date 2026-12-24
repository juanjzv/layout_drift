# frozen_string_literal: true

module LayoutDrift
  # Decides one selector's status from the baseline and the new page.
  class Classifier
    # @param selector [LayoutDrift::Selector]
    # @param baseline_count [Integer]
    # @param new_count [Integer]
    # @param same_text [Boolean]
    # @param new_texts [Array<String>] normalized text of each new match
    # @return [Array] status string, and a detail string or nil
    # @raise [LayoutDrift::Error] when a pattern match exceeds its timeout
    def self.call(selector, baseline_count, new_count, same_text, new_texts)
      new(selector, baseline_count, new_count, same_text, new_texts).status
    end

    def initialize(selector, baseline_count, new_count, same_text, new_texts)
      @selector = selector
      @baseline_count = baseline_count
      @new_count = new_count
      @same_text = same_text
      @new_texts = new_texts
    end
    private_class_method :new

    # @return [Array] status string, and a detail string or nil
    # @raise [LayoutDrift::Error] when a pattern match exceeds its timeout
    def status
      return absent_status if @new_count.zero?

      detail = expectation_detail
      return ['unexpected', detail] if detail

      [present_status, nil]
    end

    private

    def absent_status
      return ['ok', nil] if optional? && @baseline_count.zero?
      return ['count_changed', nil] if optional?

      ['missing', nil]
    end

    def optional?
      @selector.min&.zero?
    end

    def present_status
      return 'count_changed' if @baseline_count != @new_count
      return 'content_changed' unless @same_text

      'ok'
    end

    def expectation_detail
      min_failure || max_failure || pattern_failure
    end

    def min_failure
      return if @selector.min.nil? || @new_count >= @selector.min

      "min #{@selector.min} failed, found #{@new_count} matches"
    end

    def max_failure
      return if @selector.max.nil? || @new_count <= @selector.max

      "max #{@selector.max} failed, found #{@new_count} matches"
    end

    def pattern_failure
      regexp = @selector.compiled_pattern
      return if regexp.nil?

      failed = @new_texts.grep_v(regexp)
      return if failed.empty?

      pattern_detail(failed)
    rescue Regexp::TimeoutError
      raise Error, "selector #{@selector.name} pattern timed out"
    end

    def pattern_detail(failed)
      shown = shorten(failed.first)
      %(pattern "#{@selector.pattern}" failed for #{failed.length} of #{@new_texts.length} matches, found "#{shown}")
    end

    def shorten(text)
      return text if text.length <= 40

      "#{text[0, 40]}..."
    end
  end
end
