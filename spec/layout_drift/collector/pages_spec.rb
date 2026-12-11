# frozen_string_literal: true

RSpec.describe LayoutDrift::Collector::Pages do
  def page_rows(dir)
    described_class.load(dir).map do |page|
      [page.name, page.url, page.selector_set.selectors.size]
    end
  end

  def shipped_names
    %w[data_gov github_trending hacker_news rubygems rubyonrails wikipedia_main_page wikipedia_ruby]
  end

  it 'loads every shipped page as https with selectors and unique urls' do
    rows = page_rows(File.expand_path('../../../pages', __dir__))
    flags = rows.map { |_name, url, count| [url.start_with?('https://'), count.positive?] }
    urls = rows.map { |row| row[1] }

    expect([rows.map(&:first), flags.uniq, urls.uniq.size]).to eq([shipped_names, [[true, true]], 7])
  end
end
