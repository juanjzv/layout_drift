# frozen_string_literal: true

RSpec.describe LayoutDrift::Wayback::Calendar do
  def week_keys
    (36..50).map { |week| format('2026-W%02d', week) }
  end

  it 'lists the fifteen ISO weeks in the window' do
    expect(described_class.weeks).to eq(week_keys)
  end

  it 'reads the week from the first eight timestamp digits' do
    expect(described_class.week_of('20260902120000')).to eq('2026-W36')
  end
end
