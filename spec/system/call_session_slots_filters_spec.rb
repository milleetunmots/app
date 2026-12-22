require 'rails_helper'

RSpec.describe 'Réglages de RDV - filtres des sessions', type: :system do
  include Devise::Test::IntegrationHelpers

  before { driven_by :rack_test }

  let(:caller_user) do
    caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
    [
      [Date.new(2026, 11, 2), Date.new(2026, 11, 22)],
      [Date.new(2026, 11, 30), Date.new(2026, 12, 20)],
      [Date.new(2026, 10, 13), Date.new(2026, 11, 2)]
    ].each do |start_date, end_date|
      group = FactoryBot.create(:group)
      group.update!(
        call0_start_date: nil, call0_end_date: nil, call1_start_date: start_date, call1_end_date: end_date,
        call2_start_date: nil, call2_end_date: nil, call3_start_date: nil, call3_end_date: nil
      )
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
    end
    caller_user
  end

  def displayed_sections
    all('.call-session-slots-section').map { |section| section['data-section'] }
  end

  def pressed_filters
    all('.call-session-slots-filter[aria-pressed="true"] .call-session-slots-filter__label').map(&:text)
  end

  context "à l'ouverture de la page, le 13/11/2026" do
    it 'coche En cours et À venir et masque les sessions passées' do
      travel_to Date.new(2026, 11, 13)
      sign_in caller_user

      visit '/admin/reglages_de_rdv'

      expect(pressed_filters).to eq(['En cours', 'À venir'])
      expect(displayed_sections).to eq(%w[in_progress upcoming])
    end
  end

  [
    [['À venir'], ['En cours'], %w[in_progress]],
    [['En cours', 'Passées'], ['À venir', 'Passées'], %w[upcoming past]],
    [['À venir', 'Passées'], ['En cours', 'Passées'], %w[in_progress past]]
  ].each do |clicks, filters, sections|
    context "quand seuls les filtres #{filters.join(', ')} sont cochés" do
      it "n'affiche que les sections #{sections.join(', ')}" do
        travel_to Date.new(2026, 11, 13)
        sign_in caller_user
        visit '/admin/reglages_de_rdv'

        clicks.each { |label| click_link label }

        expect(pressed_filters).to eq(filters)
        expect(displayed_sections).to eq(sections)
      end
    end
  end

  context "quand aucun filtre n'est coché" do
    it 'affiche les trois sections' do
      travel_to Date.new(2026, 11, 13)
      sign_in caller_user
      visit '/admin/reglages_de_rdv'

      click_link 'En cours'
      click_link 'À venir'

      expect(pressed_filters).to be_empty
      expect(displayed_sections).to eq(%w[in_progress upcoming past])
    end
  end

  context 'avec deux sessions en cours, une à venir et une passée' do
    it 'affiche le nombre de sessions dans chaque filtre et dans chaque section' do
      travel_to Date.new(2026, 11, 13)
      group = FactoryBot.create(:group)
      group.update!(
        call0_start_date: nil, call0_end_date: nil, call1_start_date: Date.new(2026, 11, 9), call1_end_date: Date.new(2026, 11, 29),
        call2_start_date: nil, call2_end_date: nil, call3_start_date: nil, call3_end_date: nil
      )
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      sign_in caller_user

      visit '/admin/reglages_de_rdv'

      expect(all('.call-session-slots-filter').map(&:text)).to eq(['En cours (2)', 'À venir (1)', 'Passées (1)'])
      expect(find(".call-session-slots-section[data-section='in_progress'] .call-session-slots-section__count")).to have_text('2')
      expect(find(".call-session-slots-section[data-section='upcoming'] .call-session-slots-section__count")).to have_text('1')
    end
  end
end
