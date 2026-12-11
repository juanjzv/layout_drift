# frozen_string_literal: true

RSpec.describe LayoutDrift::Selector do
  it 'rejects a kind other than css or xpath' do
    selector = described_class.new(name: 'title', kind: 'regex', query: 'h1')

    expect(selector).not_to be_valid
  end
end
