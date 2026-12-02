require 'rails_helper'

RSpec.describe ActiveAdmin::ChildrenHelper, type: :helper do
  describe '#local_partner_source_departements' do
    let(:departements) { helper.local_partner_source_departements }

    it 'propose la Loire-Atlantique' do
      expect(departements).to include(['44 - Loire-Atlantique', 44])
    end

    it 'place la Loire-Atlantique entre la Haute-Loire et le Loiret' do
      values = departements.map(&:last)

      expect(values.index(44)).to eq(values.index(43) + 1)
      expect(values.index(45)).to eq(values.index(44) + 1)
    end
  end
end
