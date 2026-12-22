require 'rails_helper'

RSpec.describe ActiveAdmin::CallSessionSlotsHelper, type: :helper do
  describe '#call_session_slots_selected_sections' do
    context 'sans paramètre de filtre' do
      it 'retient les sessions en cours et à venir' do
        params = ActionController::Parameters.new({})

        expect(helper.call_session_slots_selected_sections(params)).to eq(%i[in_progress upcoming])
      end
    end

    context 'avec un paramètre de filtre vide' do
      it 'ne retient aucune section' do
        params = ActionController::Parameters.new(sections: '')

        expect(helper.call_session_slots_selected_sections(params)).to eq([])
      end
    end

    context 'avec des sections dans le désordre et une section inconnue' do
      it "retient les sections connues dans l'ordre de la page" do
        params = ActionController::Parameters.new(sections: 'past,unknown,in_progress')

        expect(helper.call_session_slots_selected_sections(params)).to eq(%i[in_progress past])
      end
    end
  end

  describe '#call_session_slots_displayed_sections' do
    context 'quand aucun filtre n\'est coché' do
      it 'affiche les trois sections' do
        expect(helper.call_session_slots_displayed_sections([])).to eq(%i[in_progress upcoming past])
      end
    end

    context 'quand des filtres sont cochés' do
      it 'affiche seulement leurs sections' do
        expect(helper.call_session_slots_displayed_sections(%i[upcoming])).to eq(%i[upcoming])
      end
    end
  end

  describe '#call_session_slots_for' do
    context 'pour une section donnée' do
      it 'retient seulement ses sessions, dans leur ordre' do
        first = { section: :upcoming, call_session: 1 }
        second = { section: :upcoming, call_session: 2 }
        slots = [first, { section: :past, call_session: 0 }, second]

        expect(helper.call_session_slots_for(:upcoming, slots)).to eq([first, second])
      end
    end
  end

  describe '#call_session_slots_nothing_displayed?' do
    context 'quand les sections affichées ont une session' do
      it 'renvoie faux' do
        slots = [{ section: :past }]

        expect(helper.call_session_slots_nothing_displayed?(%i[past], slots)).to be(false)
      end
    end

    context "quand les sections affichées n'ont aucune session" do
      it 'renvoie vrai' do
        slots = [{ section: :in_progress }]

        expect(helper.call_session_slots_nothing_displayed?(%i[past], slots)).to be(true)
      end
    end

    context "quand l'accompagnante n'a aucune session" do
      it 'renvoie vrai' do
        expect(helper.call_session_slots_nothing_displayed?([], [])).to be(true)
      end
    end
  end

  describe '#call_session_slots_filter_link' do
    context 'pour un filtre coché' do
      it 'renvoie vers la page sans ce filtre et affiche le nombre de sessions de la section' do
        slots = [{ section: :in_progress }, { section: :in_progress }, { section: :past }]

        link = Capybara.string(helper.call_session_slots_filter_link(:in_progress, %i[in_progress upcoming], slots))

        expect(link).to have_link('En cours (2)', href: '/admin/reglages_de_rdv?sections=upcoming')
        expect(link).to have_css('a[aria-pressed="true"]')
      end
    end

    context 'pour un filtre décoché' do
      it "renvoie vers la page avec ce filtre en plus, dans l'ordre de la page" do
        link = Capybara.string(helper.call_session_slots_filter_link(:in_progress, %i[past], []))

        expect(link).to have_link('En cours (0)', href: '/admin/reglages_de_rdv?sections=in_progress%2Cpast')
        expect(link).to have_css('a[aria-pressed="false"]')
      end
    end
  end

  describe '#call_session_slots_sms_label' do
    context 'pour une plage modifiable' do
      it 'annonce le SMS comme prévu' do
        expect(helper.call_session_slots_sms_label({ locked: false })).to eq('Prévu le')
      end
    end

    context 'pour une plage bloquée' do
      it 'annonce le SMS comme envoyé' do
        expect(helper.call_session_slots_sms_label({ locked: true })).to eq('Envoyé le')
      end
    end
  end

  describe '#call_session_slots_alert_label' do
    [[0, "Aujourd'hui"], [1, 'J-1'], [8, 'J-8'], [nil, nil]].each do |alert_days, label|
      context "à #{alert_days.inspect} jour(s) de la date limite" do
        it "donne l'étiquette #{label.inspect}" do
          expect(helper.call_session_slots_alert_label({ alert_days: alert_days })).to eq(label)
        end
      end
    end
  end
end
