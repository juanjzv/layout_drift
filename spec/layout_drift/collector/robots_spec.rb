# frozen_string_literal: true

RSpec.describe LayoutDrift::Collector::Robots do
  def allowed?(body, path)
    described_class.parse(body).allowed?(path)
  end

  def delay_for(body)
    described_class.parse(body).crawl_delay
  end

  it 'lets the longest matching pattern win' do
    body = "User-agent: *\nDisallow: /\nAllow: /wiki\n"

    expect([allowed?(body, '/wiki/Main_Page'), allowed?(body, '/search?q=1')]).to eq([true, false])
  end

  it 'lets Allow win when the matching patterns have the same length' do
    body = "User-agent: *\nDisallow: /same\nAllow: /same\n"

    expect(allowed?(body, '/same')).to be(true)
  end

  it 'treats * as a wildcard' do
    body = "User-agent: *\nDisallow: /search*\n"
    paths = ['/search?q=1', '/search', '/other']

    expect(paths.map { |path| allowed?(body, path) }).to eq([false, false, true])
  end

  it 'anchors a trailing $ and treats an earlier $ as literal' do
    body = "User-agent: *\nDisallow: /foo$\nDisallow: /a$b\n"
    paths = ['/foo', '/foo/x', '/a$b', '/aXb']

    expect(paths.map { |path| allowed?(body, path) }).to eq([false, true, false, true])
  end

  it 'treats an empty Disallow as matching nothing' do
    body = "User-agent: *\nDisallow:\nAllow:\n"

    expect(allowed?(body, '/wiki/Main_Page')).to be(true)
  end

  it 'uses a layout_drift-collector group instead of star rules' do
    body = "User-agent: *\nDisallow: /\n\nUser-agent: layout_drift-collector\nAllow: /wiki\n"
    paths = ['/wiki/Main_Page', '/secret']

    expect(paths.map { |path| allowed?(body, path) }).to eq([true, true])
  end

  it 'starts a new group when User-agent follows rules' do
    body = "User-agent: layout_drift-collector\nDisallow: /secret\nUser-agent: *\nAllow: /secret\n"

    expect(allowed?(body, '/secret')).to be(false)
  end

  it 'reads the crawl delay from the chosen group only' do
    star = "User-agent: *\nCrawl-delay: 30\n"
    specific = "#{star}\nUser-agent: layout_drift-collector\nDisallow: /tmp\n"
    noisy = "User-agent: *\nCrawl-delay: slow\n"

    expect([delay_for(star), delay_for(specific), delay_for(noisy)]).to eq([30.0, 0.0, 0.0])
  end

  it 'uses the highest crawl delay among chosen groups' do
    body = "user-agent: Layout_Drift-Collector\nCrawl-delay: 4\n\nUser-agent: layout_drift-collector\nCrawl-delay: 9\n"

    expect(delay_for(body)).to eq(9.0)
  end

  it 'matches agent names without case and paths with case' do
    body = "user-agent: Layout_Drift-Collector\ndisallow: /Secret\n"
    paths = ['/Secret', '/secret']

    expect(paths.map { |path| allowed?(body, path) }).to eq([false, true])
  end

  it 'keeps a group open across blank lines' do
    body = "User-agent: *\n\nDisallow: /x\n\n\nDisallow: /y\n"
    paths = ['/x', '/y', '/z']

    expect(paths.map { |path| allowed?(body, path) }).to eq([false, false, true])
  end

  it 'strips comments without treating them as blank lines' do
    body = "User-agent: *\n# note\nDisallow: /secret # tail\n"
    paths = ['/secret', '/other']

    expect(paths.map { |path| allowed?(body, path) }).to eq([false, true])
  end

  it 'allows every path or no path' do
    open = described_class.allow_all
    closed = described_class.disallow_all

    expect([open.allowed?('/a'), closed.allowed?('/a'), open.crawl_delay, closed.crawl_delay]).to eq(
      [true, false, 0.0, 0.0]
    )
  end
end
