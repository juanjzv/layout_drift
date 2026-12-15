# frozen_string_literal: true

module LayoutDrift
  module Wayback
    # Fetches one capture per week and writes the store.
    class Backfill
      # @param pages_dir [String]
      # @param dest_dir [String]
      # @param sleeper [#call] called with the seconds to wait
      # @param clock [#call] returns a monotonic time in seconds
      # @param output [#puts]
      # @return [void]
      def self.run(pages_dir, dest_dir, sleeper:, clock:, output: $stdout)
        new(pages_dir, dest_dir, sleeper, clock, output).run
      end

      def initialize(pages_dir, dest_dir, sleeper, clock, output)
        @pages = Collector::Pages.load(pages_dir)
        @store = Store.new(dest_dir)
        @client = Client.new(sleeper: sleeper, clock: clock)
        @output = output
      end

      # @return [void]
      def run
        @pages.each { |page| write_page(page) }
        totals = @pages.map { |page| Tally.announce(@store, page, @output) }
        @output.puts(Tally.done(totals))
      end

      private

      def write_page(page)
        @store.write_manifest(page.name, manifest_for(page))
      rescue StandardError => e
        @store.write_manifest(page.name, kept_or_failed(page, "#{e.class}: #{e.message}"))
      end

      def manifest_for(page)
        cdx = @client.cdx(page.url)
        return retain(page, cdx) if retain?(page, cdx)

        plan = Plan.build(page.url, cdx.rows)
        manifest(page, plan, plan.captures.map { |item| capture_row(page.name, item) })
      end

      def retain?(page, cdx)
        cdx.error || (cdx.rows.empty? && stored?(page))
      end

      def retain(page, cdx)
        kept_or_failed(page, cdx.error || 'empty cdx')
      end

      def kept_or_failed(page, message)
        existing = @store.read_manifest(page.name)
        return note_kept(page, message, existing) if stored_captures?(existing)

        failed_manifest(page, message)
      end

      def stored?(page)
        stored_captures?(@store.read_manifest(page.name))
      end

      def stored_captures?(manifest)
        manifest.is_a?(Hash) && Array(manifest['captures']).any?
      end

      def note_kept(page, message, existing)
        @output.puts("#{page.name}: kept stored captures (#{message})")
        existing
      end

      def failed_manifest(page, message)
        manifest(page, Plan.build(page.url, []), []).merge('error' => message)
      end

      def manifest(page, plan, captures)
        page_fields(page).merge(plan_fields(plan)).merge('captures' => captures)
      end

      def page_fields(page)
        {
          'page' => page.name,
          'url' => page.url,
          'from' => Calendar::STAMP_FROM,
          'to' => Calendar::STAMP_TO
        }
      end

      def plan_fields(plan)
        {
          'weeks' => plan.weeks,
          'gaps' => plan.gaps,
          'captures_found' => plan.captures.length
        }
      end

      def capture_row(page_name, item)
        return stored_row(page_name, item) if @store.fresh?(page_name, item.timestamp)

        fetched_row(page_name, item)
      end

      def stored_row(page_name, item)
        row_for(item, 200, @store.read_html(page_name, item.timestamp), nil)
      end

      def fetched_row(page_name, item)
        result = @client.capture(item.wayback_url)
        return row_for(item, result.status, nil, result.error) if result.error

        @store.write_html(page_name, item.timestamp, result.body)
        row_for(item, result.status, result.body, nil)
      end

      def row_for(item, status, body, error)
        CaptureRow.build(item, status, body, error)
      end
    end
  end
end
