require 'rails_helper'

# Plages de RDV par session d'appel : l'état de chaque ligne passe par des classes
# (couleurs dans admin/call_session_date_overrides.sass), plus par des styles en ligne
RSpec.describe 'Réglages de RDV - plages par session d’appel', type: :request do
  let(:caller_user) { FactoryBot.create(:admin_user, user_role: 'caller') }
  let(:group) { FactoryBot.create(:group, is_programmed: false) }

  before do
    # set_calls_dates recalcule les dates à la création : elles sont posées ensuite
    group.update!(
      call0_start_date: Date.current + 30.days, call0_end_date: Date.current + 40.days,
      call1_start_date: Date.current + 6.days, call1_end_date: Date.current + 16.days,
      call2_start_date: Date.current + 60.days, call2_end_date: Date.current + 70.days,
      call3_start_date: nil, call3_end_date: nil
    )
    caller_user.update!(group_subscriptions: { group.id.to_s => 5 })
    FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group.reload, call_session: 2)
    sign_in caller_user

    get '/admin/reglages_de_rdv'
  end

  def ligne(call_session)
    Capybara.string(response.body).find('tr', text: "Appel #{call_session} - #{group.name}")
  end

  it 'marque la réinitialisation d’une plage enregistrée' do
    expect(ligne(2)).to have_css('a.reset-call-session-override--persisted')
  end

  it "n'écrit plus de couleur en ligne" do
    expect(Capybara.string(response.body).find('.call-session-date-overrides-panel table').native.to_html).not_to match(/color:|border-left/)
  end
end

RSpec.describe 'Réglages de RDV - sessions et plages', type: :request do
  def section(name)
    Capybara.string(response.body).find(".call-session-slots-section[data-section='#{name}']")
  end

  def row_for(group, call_session)
    Capybara.string(response.body).find('tr', text: "Appel #{call_session} - #{group.name}")
  end

  context 'avec les trois filtres cochés, le 13/11/2026' do
    it 'range chaque session dans la section en cours, à venir ou passées' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      past_group = FactoryBot.create(:group)
      past_group.update!(call1_start_date: Date.new(2026, 11, 2), call1_end_date: Date.new(2026, 11, 12))
      current_group = FactoryBot.create(:group)
      current_group.update!(call1_start_date: Date.new(2026, 11, 2), call1_end_date: Date.new(2026, 11, 22))
      upcoming_group = FactoryBot.create(:group)
      upcoming_group.update!(call1_start_date: Date.new(2026, 11, 30), call1_end_date: Date.new(2026, 12, 20))
      [past_group, current_group, upcoming_group].each do |group|
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      end
      sign_in caller_user

      get '/admin/reglages_de_rdv', params: { sections: 'in_progress,upcoming,past' }

      expect(section('in_progress')).to have_text('Sessions en cours')
      expect(section('in_progress')).to have_css('tr', text: "Appel 1 - #{current_group.name}")
      expect(section('upcoming')).to have_text('Sessions à venir')
      expect(section('upcoming')).to have_css('tr', text: "Appel 1 - #{upcoming_group.name}")
      expect(section('past')).to have_text('Sessions passées')
      expect(section('past')).to have_css('tr', text: "Appel 1 - #{past_group.name}")
    end
  end

  context "pour une cohorte où l'accompagnante n'a que des souhaits de positionnement" do
    it 'affiche en gris, sans lien, le nombre de familles souhaitées' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group, is_programmed: false)
      group.update!(call1_start_date: Date.new(2026, 12, 3), call1_end_date: Date.new(2026, 12, 17))
      caller_user.update!(group_subscriptions: { group.id.to_s => 12 })
      sign_in caller_user

      get '/admin/reglages_de_rdv'

      row = section('upcoming').find('tr', text: "Appel 1 - #{group.name}")
      expect(row).to have_css('span.txt-grey', text: '12')
      expect(row).to have_no_link('12')
    end
  end

  context 'pour un super_admin qui ne suit aucune famille' do
    it 'affiche un message et aucune section' do
      super_admin = FactoryBot.create(:admin_user, user_role: 'super_admin')
      sign_in super_admin

      get '/admin/reglages_de_rdv'

      page = Capybara.string(response.body)
      expect(page).to have_no_css('.call-session-slots-section')
      expect(page).to have_text("Aucune session d'appel pour le moment.")
    end
  end

  [
    [Time.zone.local(2026, 11, 13, 23), true],
    [Time.zone.local(2026, 11, 14, 10), false]
  ].each do |moment, editable|
    context "le #{I18n.l(moment, format: '%d/%m/%Y à %Hh')}, pour une plage dont le SMS part le 14/11/2026" do
      it "#{editable ? 'laisse la plage modifiable' : 'bloque la plage'} jusqu'au 13/11/2026" do
        travel_to moment
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: Date.new(2026, 11, 17), call0_end_date: Date.new(2026, 12, 7))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
        sign_in caller_user

        get '/admin/reglages_de_rdv'

        row = row_for(group, 0)
        expect(row.has_css?('input.call-session-override-start')).to be(editable)
        expect(row).to have_css('td', text: '13/11/2026')
        expect(row.has_text?('Délai dépassé')).to be(!editable)
      end
    end
  end

  [
    [Time.zone.local(2026, 11, 13, 23), 'Prévu le 14/11/2026', true],
    [Time.zone.local(2026, 11, 14, 0), 'Envoyé le 14/11/2026', false],
    [Time.zone.local(2026, 11, 20, 10), 'Envoyé le 14/11/2026', false]
  ].each do |moment, sms_text, editable|
    context "le #{I18n.l(moment, format: '%d/%m/%Y à %Hh')}, pour une plage dont le SMS part le 14/11/2026" do
      it "affiche « #{sms_text} » dans la colonne SMS" do
        travel_to moment
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: Date.new(2026, 11, 17), call0_end_date: Date.new(2026, 12, 7))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
        sign_in caller_user

        get '/admin/reglages_de_rdv'

        row = row_for(group, 0)
        expect(row).to have_text(sms_text)
        expect(row.has_css?('input.call-session-override-start')).to be(editable)
      end
    end
  end

  context 'pour une session en cours dont la plage commence plus tard' do
    it 'laisse la plage modifiable et calcule ses dates sur le début de la plage' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call1_start_date: Date.new(2026, 11, 9), call1_end_date: Date.new(2026, 12, 13))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 1,
                                                     start_date: Date.new(2026, 11, 23), end_date: Date.new(2026, 12, 13))
      sign_in caller_user

      get '/admin/reglages_de_rdv'

      row = section('in_progress').find('tr', text: "Appel 1 - #{group.name}")
      expect(row).to have_css('input.call-session-override-start')
      expect(row).to have_css('.call-session-override-modification-deadline', text: '19/11/2026')
      expect(row).to have_text('Prévu le 20/11/2026')
    end
  end

  context 'pour une plage personnalisée qui commence après la session' do
    it 'affiche la date limite et la date du SMS calculées sur le début de la plage' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call2_start_date: Date.new(2026, 11, 30), call2_end_date: Date.new(2026, 12, 20))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 2,
                                                     start_date: Date.new(2026, 12, 5), end_date: Date.new(2026, 12, 20))
      sign_in caller_user

      get '/admin/reglages_de_rdv'

      row = row_for(group, 2)
      expect(row).to have_css('.call-session-override-modification-deadline', text: '01/12/2026')
      expect(row).to have_text('Prévu le 02/12/2026')
    end
  end

  context "pour une session à venir dont le SMS part aujourd'hui" do
    it 'range la session dans les sessions à venir et bloque sa plage' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call2_start_date: Date.new(2026, 11, 16), call2_end_date: Date.new(2026, 12, 6))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      sign_in caller_user

      get '/admin/reglages_de_rdv'

      row = section('upcoming').find('tr', text: "Appel 2 - #{group.name}")
      expect(row).to have_css('.call-session-override-locked-range', text: '16/11/2026 → 06/12/2026')
      expect(row).to have_no_css('input')
    end
  end

  context 'pour une plage personnalisée bloquée' do
    it 'grise la plage, sans réinitialisation ni bordure, et garde le lien vers les familles' do
      travel_to Date.new(2026, 11, 20)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call0_start_date: Date.new(2026, 11, 9), call0_end_date: Date.new(2026, 11, 29))
      3.times do
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      end
      FactoryBot.create(:call_session_date_override, :saved_earlier, admin_user: caller_user, group: group, call_session: 0,
                                                     start_date: Date.new(2026, 11, 17), end_date: Date.new(2026, 11, 29))
      sign_in caller_user

      get '/admin/reglages_de_rdv'

      row = row_for(group, 0)
      expect(row).to have_css('.call-session-override-locked-range i.fa-lock')
      expect(row).to have_no_css('input')
      expect(row).to have_no_css('.reset-call-session-override')
      expect(row).to have_no_css('.call-session-override-border--persisted')
      expect(row).to have_css('td', text: 'Délai dépassé')
      expect(row).to have_link('3', href: /group_id_in%5D%5B%5D=#{group.id}(\D|\z)/)
    end
  end

  context 'avec le seul filtre Passées coché et aucune session passée' do
    it 'affiche le message, sans section' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(
        call0_start_date: nil, call0_end_date: nil, call1_start_date: Date.new(2026, 11, 2), call1_end_date: Date.new(2026, 11, 22),
        call2_start_date: nil, call2_end_date: nil, call3_start_date: nil, call3_end_date: nil
      )
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      sign_in caller_user

      get '/admin/reglages_de_rdv', params: { sections: 'past' }

      page = Capybara.string(response.body)
      expect(page).to have_no_css('.call-session-slots-section')
      expect(page).to have_text("Aucune session d'appel pour le moment.")
    end
  end

  context 'avec le seul filtre Passées coché' do
    it 'affiche une session passée, avec sa plage bloquée' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call3_start_date: Date.new(2026, 10, 13), call3_end_date: Date.new(2026, 11, 2))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      sign_in caller_user

      get '/admin/reglages_de_rdv', params: { sections: 'past' }

      row = section('past').find('tr', text: "Appel 3 - #{group.name}")
      expect(row).to have_css('.call-session-override-locked-range')
      expect(row).to have_no_css('input')
    end
  end

  [
    ['non personnalisée', Date.new(2026, 11, 17), nil, "Aujourd'hui"],
    ['non personnalisée', Date.new(2026, 11, 18), nil, 'J-1'],
    ['non personnalisée', Date.new(2026, 11, 25), nil, 'J-8'],
    ['non personnalisée', Date.new(2026, 11, 26), nil, nil],
    ['personnalisée', Date.new(2026, 11, 17), Date.new(2026, 11, 19), nil]
  ].each do |customization, session_start, slot_start, tag|
    context "le 13/11/2026, pour une plage #{customization} qui commence le #{(slot_start || session_start).strftime('%d/%m/%Y')}" do
      it(tag ? "porte l'étiquette « #{tag} » et un fond orangé, sans bordure" : "n'a ni étiquette, ni fond orangé, ni bordure") do
        travel_to Date.new(2026, 11, 13)
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call1_start_date: session_start, call1_end_date: session_start + 20.days)
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
        if slot_start
          FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 1,
                                                         start_date: slot_start, end_date: group.call1_end_date)
        end
        sign_in caller_user

        get '/admin/reglages_de_rdv'

        row = row_for(group, 1)
        if tag
          expect(row).to have_css('.call-session-override-alert-tag', exact_text: tag)
          expect(row[:class]).to include('call-session-override-row--alert')
        else
          expect(row).to have_no_css('.call-session-override-alert-tag')
          expect(row[:class].to_s).not_to include('call-session-override-row--alert')
        end
        expect(row).to have_no_css('[class*="border"]')
        expect(row).to have_no_css('.call-session-override-modification-deadline--alert')
      end
    end
  end

  context 'le 13/11/2026, quand la plage d’une session du 30/11/2026 au 20/12/2026 commence désormais le 05/12/2026' do
    it 'enregistre la plage et affiche la date limite et la date du SMS recalculées' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call2_start_date: Date.new(2026, 11, 30), call2_end_date: Date.new(2026, 12, 20))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      sign_in caller_user

      post '/admin/reglages_de_rdv/upsert_call_session_date_override',
           params: { group_id: group.id, call_session: 2, start_date: '2026-12-05', end_date: '2026-12-20' }
      expect(response).to have_http_status(:ok)
      get '/admin/reglages_de_rdv'

      row = row_for(group, 2)
      expect(row).to have_css('.call-session-override-modification-deadline', exact_text: '01/12/2026')
      expect(row).to have_text('Prévu le 02/12/2026')
      expect(row.find('a.reset-call-session-override', visible: :all)[:style].to_s).not_to include('display: none')
      expect(row).to have_no_css('[class*="border"]')
    end
  end

  [
    ['2026-11-14', :unprocessable_entity, Date.new(2026, 11, 23), '20/11/2026'],
    ['2026-11-16', :unprocessable_entity, Date.new(2026, 11, 23), '20/11/2026'],
    ['2026-11-17', :ok, Date.new(2026, 11, 17), '14/11/2026']
  ].each do |start_date, status, saved_start_date, sms_date|
    context "le 13/11/2026, quand une plage du 23/11/2026 au 29/11/2026 est avancée au #{Date.parse(start_date).strftime('%d/%m/%Y')}" do
      it(status == :ok ? 'enregistre la plage, encore modifiable' : 'refuse la plage avec la première date possible') do
        travel_to Date.new(2026, 11, 13)
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: Date.new(2026, 11, 9), call0_end_date: Date.new(2026, 11, 29))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
        override = FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 0,
                                                                  start_date: Date.new(2026, 11, 23), end_date: Date.new(2026, 11, 29))
        sign_in caller_user

        post '/admin/reglages_de_rdv/upsert_call_session_date_override',
             params: { group_id: group.id, call_session: 0, start_date: start_date, end_date: '2026-11-29' }

        expect(response).to have_http_status(status)
        expect(response.parsed_body['errors'])
          .to eq(status == :ok ? nil : ['La plage de RDV ne peut pas commencer avant le 17/11/2026.'])
        expect(override.reload.start_date).to eq(saved_start_date)

        get '/admin/reglages_de_rdv'

        row = row_for(group, 0)
        expect(row).to have_css('input.call-session-override-start')
        expect(row).to have_text("Prévu le #{sms_date}")
      end
    end
  end

  [
    ['change la fin', '2026-11-16', '2026-11-25'],
    ['repousse le début', '2026-11-20', '2026-11-29']
  ].each do |change, start_date, end_date|
    context "quand une requête directe #{change} d’une plage bloquée" do
      it 'refuse la modification et garde la plage enregistrée' do
        travel_to Date.new(2026, 11, 13)
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: Date.new(2026, 11, 9), call0_end_date: Date.new(2026, 11, 29))
        override = FactoryBot.create(:call_session_date_override, :saved_earlier, admin_user: caller_user, group: group, call_session: 0,
                                                                                  start_date: Date.new(2026, 11, 16),
                                                                                  end_date: Date.new(2026, 11, 29))
        sign_in caller_user

        post '/admin/reglages_de_rdv/upsert_call_session_date_override',
             params: { group_id: group.id, call_session: 0, start_date: start_date, end_date: end_date }

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['errors']).to eq(["Cette plage de RDV n'est plus modifiable : sa date limite est dépassée."])
        expect(override.reload).to have_attributes(start_date: Date.new(2026, 11, 16), end_date: Date.new(2026, 11, 29))
      end
    end
  end

  context 'quand une requête directe personnalise une session dont la plage par défaut est bloquée' do
    it "refuse la modification et n'enregistre aucune plage" do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call0_start_date: Date.new(2026, 11, 9), call0_end_date: Date.new(2026, 11, 29))
      sign_in caller_user

      post '/admin/reglages_de_rdv/upsert_call_session_date_override',
           params: { group_id: group.id, call_session: 0, start_date: '2026-11-20', end_date: '2026-11-29' }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(CallSessionDateOverride.where(group: group)).to be_empty
    end
  end

  [
    [Date.new(2026, 11, 9), '2026-11-17'],
    [Date.new(2026, 11, 17), '2026-11-17'],
    [Date.new(2026, 11, 30), '2026-11-30']
  ].each do |session_start, first_day|
    context "le 13/11/2026, pour une session qui commence le #{session_start.strftime('%d/%m/%Y')}" do
      it "propose un début de plage à partir du #{Date.parse(first_day).strftime('%d/%m/%Y')}" do
        travel_to Date.new(2026, 11, 13)
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: session_start, call0_end_date: Date.new(2026, 12, 20))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
        FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 0,
                                                       start_date: Date.new(2026, 12, 5), end_date: Date.new(2026, 12, 20))
        sign_in caller_user

        get '/admin/reglages_de_rdv'

        expect(row_for(group, 0).find('input.call-session-override-start')[:min]).to eq(first_day)
      end
    end
  end

  [
    [Date.new(2026, 11, 16), false],
    [Date.new(2026, 11, 17), true]
  ].each do |session_start, resettable|
    context "le 13/11/2026, pour une plage personnalisée d’une session qui commence le #{session_start.strftime('%d/%m/%Y')}" do
      it(resettable ? "affiche l'icône de réinitialisation" : "n'affiche pas l'icône de réinitialisation") do
        travel_to Date.new(2026, 11, 13)
        caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: session_start, call0_end_date: Date.new(2026, 12, 20))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
        FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 0,
                                                       start_date: Date.new(2026, 12, 5), end_date: Date.new(2026, 12, 20))
        sign_in caller_user

        get '/admin/reglages_de_rdv'

        row = row_for(group, 0)
        expect(row).to have_css('input.call-session-override-start')
        expect(row.has_css?('a.reset-call-session-override')).to be(resettable)
      end
    end
  end

  context 'le 13/11/2026, quand la plage d’une session commencée le 09/11/2026 est modifiée' do
    it 'enregistre la plage, toujours sans icône de réinitialisation' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call0_start_date: Date.new(2026, 11, 9), call0_end_date: Date.new(2026, 11, 29))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 0,
                                                     start_date: Date.new(2026, 11, 23), end_date: Date.new(2026, 11, 29))
      sign_in caller_user

      post '/admin/reglages_de_rdv/upsert_call_session_date_override',
           params: { group_id: group.id, call_session: 0, start_date: '2026-11-20', end_date: '2026-11-29' }
      expect(response).to have_http_status(:ok)
      get '/admin/reglages_de_rdv'

      expect(row_for(group, 0)).to have_no_css('a.reset-call-session-override', visible: :all)
    end
  end

  context 'le 13/11/2026, quand la réinitialisation ramènerait la plage au 16/11/2026' do
    it 'refuse la réinitialisation avec un message et garde la plage enregistrée' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call0_start_date: Date.new(2026, 11, 16), call0_end_date: Date.new(2026, 12, 6))
      override = FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 0,
                                                                start_date: Date.new(2026, 11, 23), end_date: Date.new(2026, 12, 6))
      sign_in caller_user

      delete '/admin/reglages_de_rdv/reset_call_session_date_override', params: { group_id: group.id, call_session: 0 }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['errors'])
        .to eq(["La plage de RDV ne peut plus être réinitialisée : la session d'appel commence avant le 17/11/2026."])
      expect(CallSessionDateOverride.find(override.id))
        .to have_attributes(start_date: Date.new(2026, 11, 23), end_date: Date.new(2026, 12, 6))
    end
  end

  context "quand la cohorte n'existe pas" do
    it 'refuse la plage' do
      sign_in FactoryBot.create(:admin_user, user_role: 'caller')

      post '/admin/reglages_de_rdv/upsert_call_session_date_override',
           params: { group_id: 0, call_session: 0, start_date: '2026-11-20', end_date: '2026-11-29' }

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  context 'quand une plage commence avant la session de la cohorte' do
    it 'refuse la plage avec un message et garde la plage enregistrée' do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call2_start_date: Date.new(2026, 11, 30), call2_end_date: Date.new(2026, 12, 20))
      override = FactoryBot.create(:call_session_date_override, admin_user: caller_user, group: group, call_session: 2,
                                                                start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 20))
      sign_in caller_user

      post '/admin/reglages_de_rdv/upsert_call_session_date_override',
           params: { group_id: group.id, call_session: 2, start_date: '2026-11-29', end_date: '2026-12-20' }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['errors'].map(&:strip))
        .to include('La plage de RDV ne peut pas commencer avant le début de la session d’appel.')
      expect(override.reload.start_date).to eq(Date.new(2026, 12, 1))
    end
  end

  context 'le 13/11/2026, pour une plage non personnalisée à J-6 de sa date limite' do
    it "retire l'étiquette quand la plage est personnalisée et la remet après réinitialisation" do
      travel_to Date.new(2026, 11, 13)
      caller_user = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group)
      group.update!(call1_start_date: Date.new(2026, 11, 23), call1_end_date: Date.new(2026, 12, 13))
      FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: caller_user)
      sign_in caller_user

      post '/admin/reglages_de_rdv/upsert_call_session_date_override',
           params: { group_id: group.id, call_session: 1, start_date: '2026-11-30', end_date: '2026-12-13' }
      get '/admin/reglages_de_rdv'

      row = row_for(group, 1)
      expect(row).to have_css('.call-session-override-modification-deadline', exact_text: '26/11/2026')
      expect(row).to have_no_css('.call-session-override-alert-tag')
      expect(row[:class].to_s).not_to include('call-session-override-row--alert')
      expect(row['data-session-alert-label']).to eq('J-6')

      delete '/admin/reglages_de_rdv/reset_call_session_date_override', params: { group_id: group.id, call_session: 1 }
      get '/admin/reglages_de_rdv'

      row = row_for(group, 1)
      expect(row).to have_css('.call-session-override-modification-deadline', exact_text: '19/11/2026')
      expect(row).to have_css('.call-session-override-alert-tag', exact_text: 'J-6')
      expect(row[:class]).to include('call-session-override-row--alert')
    end
  end
end
