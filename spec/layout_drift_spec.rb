# frozen_string_literal: true

RSpec.describe LayoutDrift do
  it 'reports version 0.1.0.pre' do
    expect(LayoutDrift::VERSION).to eq('0.1.0.pre')
  end
end
