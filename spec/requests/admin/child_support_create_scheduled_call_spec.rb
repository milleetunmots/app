require 'rails_helper'

RSpec.describe 'Admin child support - création de RDV par l’accompagnante', type: :request do
  let(:supporter_email) { 'awa@1001mots.org' }
  let(:supporter) do
    FactoryBot.create(:admin_user,
      user_role: 'caller',
      email: supporter_email,
      can_send_automatic_sms: true,
      calendly_user_uri: 'https://api.calendly.com/users/abc123',
      aircall_phone_number: '+33123456789'
    )
  end
  let!(:group) { FactoryBot.create(:group, started_at: Date.current.beginning_of_week(:monday)) }
  let!(:parent) { FactoryBot.create(:parent) }
  let!(:child) { FactoryBot.create(:child, parent1: parent, group: group, group_status: 'active') }
  let!(:child_support) { child.child_support.tap { |cs| cs.update!(supporter: supporter) } }

  let(:booking_url) { 'https://calendly.com/d/one-off-xyz789' }
  let(:one_off_response) do
    { 'resource' => { 'booking_url' => booking_url } }
  end

  let(:action_path) do
    "/admin/child_supports/#{child_support.id}/create_scheduled_call?parent_id=#{parent.id}"
  end

  before do
    stub_request(:post, 'https://api.calendly.com/one_off_event_types')
      .to_return(status: 201, body: one_off_response.to_json, headers: { 'Content-Type' => 'application/json' })
    sign_in supporter
  end

  describe 'affichage de la zone RDV sur la fiche de suivi' do
    let(:edit_path) { "/admin/child_supports/#{child_support.id}/edit?r=true" }

    it 'affiche le bouton Créer un rdv quand le supporter est éligible' do
      get edit_path
      expect(response.body).to include('Créer un rdv')
      expect(response.body).not_to include('La prise des rdv n&#39;est pas activée')
    end

    context 'quand l’envoi automatique est désactivé' do
      before { supporter.update!(can_send_automatic_sms: false) }

      it 'masque Créer un rdv mais garde Relancer' do
        get edit_path
        expect(response.body).not_to include('Créer un rdv')
        expect(response.body).to include('Relancer')
      end
    end

    context 'quand la fiche a deux parents contactables' do
      let!(:parent2) { FactoryBot.create(:parent) }

      before { child.update!(parent2: parent2, should_contact_parent2: true) }

      it 'demande un choix explicite entre les deux parents' do
        get edit_path
        expect(response.body).to include('(Parent 1)')
        expect(response.body).to include('(Parent 2)')
        expect(response.body).to include("create_scheduled_call?parent_id=#{parent.id}")
        expect(response.body).to include("create_scheduled_call?parent_id=#{parent2.id}")
      end
    end

    context 'après un RDV non honoré' do
      let(:group) { FactoryBot.create(:group, started_at: 1.week.ago.to_date.beginning_of_week(:monday)) }

      before do
        FactoryBot.create(:scheduled_call,
          status: 'scheduled',
          call_session: 0,
          child_support: child_support,
          parent: parent,
          scheduled_at: 1.day.ago)
      end

      it 'propose Relancer et Créer un rdv quand le statut de l’appel est vide' do
        get edit_path
        expect(response.body).to include('RDV non honoré')
        expect(response.body).to include('Relancer')
        expect(response.body).to include('Créer un rdv')
      end

      it 'propose Relancer et Créer un rdv quand le statut de l’appel est incomplet' do
        child_support.update_column(:call0_status, ChildSupport.human_attribute_name('call_status.5_unfinished'))
        get edit_path
        expect(response.body).to include('RDV non honoré')
        expect(response.body).to include('Relancer')
        expect(response.body).to include('Créer un rdv')
      end

      it 'ne propose plus de relance une fois l’appel réussi' do
        child_support.update_column(:call0_status, ChildSupport.human_attribute_name('call_status.1_ok'))
        get edit_path
        expect(response.body).not_to include('RDV non honoré')
        expect(response.body).not_to include('Relancer')
      end
    end

    context 'quand la cohorte n’a plus de session en cours ni à venir' do
      # les dates call0..call3 sont dérivées de started_at, toutes dans le passé ici
      before { group.update!(started_at: 1.year.ago.to_date.beginning_of_week(:monday)) }

      it 'masque le bouton plutôt que de le laisser en erreur' do
        get edit_path
        expect(response.body).not_to include('Créer un rdv')
      end
    end

    context 'quand un reader consulte la fiche' do
      let(:reader) { FactoryBot.create(:admin_user, user_role: 'reader') }

      before { sign_in reader }

      it 'ne lui propose ni Créer un rdv ni Relancer' do
        get edit_path
        expect(response.body).not_to include('Créer un rdv')
        expect(response.body).not_to include('Relancer')
      end
    end
  end

  describe 'permissions' do
    context 'quand un reader déclenche l’action' do
      let(:reader) { FactoryBot.create(:admin_user, user_role: 'reader') }

      before { sign_in reader }

      it 'refuse la création et n’appelle pas Calendly' do
        get action_path
        expect(response).to have_http_status(:redirect)
        expect(response.location).not_to include('create_scheduled_call')
        expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
      end

      it 'refuse la relance sans ouvrir le message ni appeler Calendly' do
        get "/admin/child_supports/#{child_support.id}/scheduled_call_reminder?parent_id=#{parent.id}"
        expect(response).to have_http_status(:redirect)
        expect(response.location).not_to include('template=scheduled_call_reminder')
        expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
      end
    end
  end

  context 'quand aucun RDV actif n’existe et qu’un lien est en cache' do
    let(:cached_url) { 'https://calendly.com/d/cached-link?utm_campaign=call0' }

    before do
      parent.update!(calendly_booking_urls: { 'call0' => cached_url })
    end

    it 'réutilise le lien existant sans appel à l’API Calendly' do
      get action_path
      expect(response.headers['Location']).to start_with('https://calendly.com/d/cached-link')
      expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
    end

    it 'ajoute le préremplissage du parent au lien en cache' do
      get action_path
      params = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h
      expect(params['utm_campaign']).to eq('call0')
      expect(params['name']).to eq("#{parent.first_name} #{parent.last_name}")
      expect(params['first_name']).to eq(parent.first_name)
      expect(params['last_name']).to eq(parent.last_name)
    end

    it 'préremplit l’e-mail du parent quand il en a un' do
      parent.update!(email: 'parent@example.com')
      get action_path
      params = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h
      expect(params['email']).to eq('parent@example.com')
    end

    it 'préremplit l’e-mail générique quand le parent n’en a pas' do
      parent.update!(email: nil)
      get action_path
      params = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h
      expect(params['email']).to eq('rdv@1001mots.org')
    end

    it 'conserve l’e-mail déjà présent dans le lien en cache' do
      parent.update!(email: 'parent@example.com',
                     calendly_booking_urls: { 'call0' => "#{cached_url}&email=deja%40example.com" })
      get action_path
      params = URI.decode_www_form(URI.parse(response.headers['Location']).query).to_h
      expect(params['email']).to eq('deja@example.com')
    end
  end

  context 'quand aucun lien n’est en cache' do
    it 'génère un one-off event type ciblant ce parent et redirige vers le lien' do
      get action_path
      expect(WebMock).to have_requested(:post, 'https://api.calendly.com/one_off_event_types').once
      expect(response.headers['Location']).to include(booking_url)
      expect(response.headers['Location']).to include("utm_content=#{parent.security_token}")
    end
  end

  context 'quand un RDV actif existe déjà pour la session' do
    before do
      parent.update!(calendly_booking_urls: { 'call0' => 'https://calendly.com/d/cached-link' })
      FactoryBot.create(:scheduled_call,
        calendly_event_uri: 'https://api.calendly.com/scheduled_events/existing',
        status: 'scheduled',
        call_session: 0,
        child_support: child_support,
        parent: parent,
        scheduled_at: 2.days.from_now
      )
    end

    it 'génère un nouveau lien malgré le lien en cache' do
      get action_path
      expect(WebMock).to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
        .with(body: hash_including('duration' => 30)).once
      expect(response.headers['Location']).to include(booking_url)
    end
  end

  context 'quand aucune session n’est active mais qu’une session future existe' do
    let!(:group) { FactoryBot.create(:group, started_at: 10.days.from_now.to_date.next_occurring(:monday)) }

    it 'génère un lien pour la session future avec les dates de la cohorte' do
      get action_path
      expect(WebMock).to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
        .with(body: hash_including(
          'date_setting' => {
            'type' => 'date_range',
            'start_date' => group.call0_start_date.to_s,
            'end_date' => group.call0_end_date.to_s
          }
        ))
      expect(response.headers['Location']).to include(booking_url)
    end
  end

  context 'quand le supporter a can_send_automatic_sms = false' do
    before { supporter.update!(can_send_automatic_sms: false) }

    it 'refuse avec le message de fonctionnalité désactivée' do
      get action_path
      expect(response).to redirect_to(edit_admin_child_support_path(child_support))
      expect(flash[:alert]).to eq("La prise des rdv n'est pas activée")
    end
  end

  context 'quand BETA_TEST_CALLERS_EMAIL ne contient pas l’e-mail de l’accompagnante' do
    before do
      stub_const('ENV', ENV.to_h.merge('BETA_TEST_CALLERS_EMAIL' => 'other@1001mots.org'))
    end

    it 'crée quand même le lien de RDV' do
      get action_path
      expect(response.headers['Location']).to include(booking_url)
    end
  end

  context 'quand BETA_TEST_CALLERS_EMAIL est absente' do
    before { stub_const('ENV', ENV.to_h.except('BETA_TEST_CALLERS_EMAIL')) }

    it 'crée quand même le lien de RDV' do
      get action_path
      expect(response.headers['Location']).to include(booking_url)
    end
  end

  describe 'action de relance (scheduled_call_reminder)' do
    let(:reminder_path) do
      "/admin/child_supports/#{child_support.id}/scheduled_call_reminder?parent_id=#{parent.id}"
    end

    it 'redirige vers le message de relance prérempli, sans liste bêta' do
      get reminder_path
      expect(response.location).to include('template=scheduled_call_reminder')
      expect(response.location).to include("parent_id=#{parent.id}")
    end

    context 'quand un lien est en cache et qu’aucun RDV n’a été pris' do
      before { parent.update!(calendly_booking_urls: { 'call0' => 'https://calendly.com/d/cached-link' }) }

      it 'réutilise le lien sans appel à l’API Calendly' do
        get reminder_path
        expect(response.location).to include('template=scheduled_call_reminder')
        expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
      end
    end

    # les liens one-off Calendly ne servent qu'une fois : celui du RDV non
    # honoré est consommé, le renvoyer mène la famille à une page expirée
    context 'après un RDV non honoré' do
      let(:group) { FactoryBot.create(:group, started_at: 1.week.ago.to_date.beginning_of_week(:monday)) }
      let!(:missed_call) do
        FactoryBot.create(:scheduled_call,
          status: 'scheduled',
          call_session: 0,
          child_support: child_support,
          parent: parent,
          scheduled_at: 1.day.ago)
      end

      before { parent.update!(calendly_booking_urls: { 'call0' => 'https://calendly.com/d/used-link' }) }

      it 'génère un nouveau lien pour ce parent avant d’ouvrir le message de relance' do
        get reminder_path
        expect(WebMock).to have_requested(:post, 'https://api.calendly.com/one_off_event_types').once
        expect(parent.reload.calendly_booking_urls['call0']).to start_with(booking_url)
        expect(response.location).to include('template=scheduled_call_reminder')
      end

      it 'propose le message de relance avec le nouveau lien' do
        get reminder_path
        follow_redirect!
        expect(response.body).to include(booking_url)
        expect(response.body).not_to include('used-link')
      end

      context 'quand Calendly refuse la génération' do
        before do
          stub_request(:post, 'https://api.calendly.com/one_off_event_types')
            .to_return(status: 400, body: { 'message' => 'Invalid request' }.to_json, headers: { 'Content-Type' => 'application/json' })
        end

        it 'n’ouvre pas le message avec le lien déjà utilisé' do
          get reminder_path
          expect(response).to redirect_to(edit_admin_child_support_path(child_support))
          expect(flash[:alert]).to be_present
        end
      end
    end

    context 'quand le supporter a can_send_automatic_sms = false' do
      before { supporter.update!(can_send_automatic_sms: false) }

      it 'refuse avec le message de fonctionnalité désactivée et ne génère aucun lien' do
        get reminder_path
        expect(response).to redirect_to(edit_admin_child_support_path(child_support))
        expect(flash[:alert]).to eq("La prise des rdv n'est pas activée")
        expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
      end
    end
  end

  context 'quand le parent est à ne pas contacter' do
    before { child.update!(should_contact_parent1: false) }

    it 'refuse la création' do
      get action_path
      expect(flash[:alert]).to eq('Ce parent est à ne pas contacter')
      expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
    end
  end

  context 'quand l’API Calendly renvoie une erreur' do
    let!(:existing_scheduled_call) do
      FactoryBot.create(:scheduled_call,
        calendly_event_uri: 'https://api.calendly.com/scheduled_events/existing',
        status: 'scheduled',
        call_session: 0,
        child_support: child_support,
        parent: parent,
        scheduled_at: 2.days.from_now
      )
    end

    before do
      stub_request(:post, 'https://api.calendly.com/one_off_event_types')
        .to_return(status: 400, body: { 'message' => 'Invalid request' }.to_json, headers: { 'Content-Type' => 'application/json' })
    end

    it 'envoie l’erreur à Rollbar sans le corps de la réponse Calendly' do
      expect(Rollbar).to receive(:error) do |_message, details|
        expect(details[:child_support_id]).to eq(child_support.id)
        expect(details[:errors]).to all(satisfy { |e| !e.is_a?(Hash) || !e.key?(:error) })
      end
      get action_path
    end

    it 'transmet à Rollbar le statut et l’erreur Calendly pour le diagnostic' do
      expect(Rollbar).to receive(:error) do |_message, details|
        expect(details[:errors].first).to include(
          status: 400,
          calendly_error: { 'message' => 'Invalid request' },
          date_setting: hash_including(:start_date, :end_date)
        )
      end
      get action_path
    end

    it 'affiche un message d’erreur générique' do
      get action_path
      expect(flash[:alert]).to eq('La génération du lien de RDV a échoué, veuillez réessayer plus tard')
    end

    it 'ne modifie aucun ScheduledCall' do
      allow(Rollbar).to receive(:error)
      get action_path
      expect(existing_scheduled_call.reload.status).to eq('scheduled')
    end
  end

  context 'quand l’accompagnante n’est pas celle de la fiche de suivi' do
    let(:other_caller) do
      FactoryBot.create(:admin_user, user_role: 'caller', can_send_automatic_sms: true)
    end

    before { sign_in other_caller }

    it 'refuse l’accès' do
      get action_path
      expect(response).not_to redirect_to(booking_url)
      expect(WebMock).not_to have_requested(:post, 'https://api.calendly.com/one_off_event_types')
    end
  end
end
