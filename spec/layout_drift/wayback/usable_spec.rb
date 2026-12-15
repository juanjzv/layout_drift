# frozen_string_literal: true

RSpec.describe LayoutDrift::Wayback::Usable do
  def wide(text)
    "#{text}#{'x' * described_class::MIN_BYTES}"
  end

  it 'rejects a body under 512 bytes' do
    expect(described_class.reason('short')).to eq('too small')
  end

  it 'rejects an archive miss' do
    body = wide('The Wayback Machine has not archived that URL')

    expect(described_class.reason(body)).to eq('archive miss')
  end

  it 'rejects an archive error page' do
    body = wide('Got an HTTP 404 response at the Wayback Machine')

    expect(described_class.reason(body)).to eq('archive error')
  end

  it 'rejects an access wall' do
    body = wide('Attention Required from Cloudflare')

    expect(described_class.reason(body)).to eq('access wall')
  end

  it 'rejects a captcha wall' do
    expect(described_class.reason(wide('g-recaptcha'))).to eq('captcha wall')
  end

  it 'rejects a browser verification wall' do
    expect(described_class.reason(wide('cf-browser-verification'))).to eq('captcha wall')
  end

  it 'keeps a page that only mentions captcha' do
    expect(described_class.reason(wide('<p>The word captcha is in this article.</p>'))).to be_nil
  end
end
