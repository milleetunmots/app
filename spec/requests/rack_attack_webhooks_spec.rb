require 'rails_helper'

RSpec.describe 'Rack::Attack webhooks Spot-Hit', :rack_attack, type: :request do
  include ActiveJob::TestHelper

  let(:spot_hit_ip) { '194.165.15.254' }

  def with_webhook_ips(value)
    stub_const('ENV', ENV.to_h.merge('SPOT_HIT_WEBHOOK_IPS' => value))
  end

  def post_rcs_data(ip:)
    post '/spot_hit/rcs_data', params: { 'events' => [] }.to_json, headers: { 'CONTENT_TYPE' => 'application/json', 'REMOTE_ADDR' => ip }
    response.status
  end

  before do
    travel_to Time.zone.local(2026, 12, 10, 10)
    allow(Rollbar).to receive(:error)
  end

  context 'avec une liste d’adresses vide' do
    before { with_webhook_ips('') }

    it 'accepte et met en traitement une rafale de 40 notifications RCS' do
      statuses = []

      expect do
        40.times { statuses << post_rcs_data(ip: spot_hit_ip) }
      end.to have_enqueued_job(Events::TextMessage::ProcessRcsDataJob).exactly(40).times

      expect(statuses).to all(eq(200))
      expect(Rollbar).not_to have_received(:error)
    end

    it 'traite 10 accusés SMS dans la même seconde' do
      expect do
        10.times { get '/spot_hit/status', params: { id_message: '42', statut: '1' }, headers: { 'REMOTE_ADDR' => spot_hit_ip } }
      end.to have_enqueued_job(Events::TextMessage::UpdateTextMessageStatusJob).exactly(10).times

      expect(response).to have_http_status(:ok)
    end

    it 'traite 10 réponses SMS dans la même seconde' do
      parent = FactoryBot.create(:parent, phone_number: '0612345678')

      10.times do |index|
        get '/spot_hit/response', params: { numero: '0612345678', message: "Réponse #{index}", id: index.to_s, date: Time.zone.now.to_i }, headers: { 'REMOTE_ADDR' => spot_hit_ip }
      end

      expect(response).to have_http_status(:ok)
      expect(Events::TextMessage.where(related: parent, originated_by_app: false).count).to eq(10)
    end

    it 'traite 10 STOP SMS dans la même seconde' do
      parent = FactoryBot.create(:parent, phone_number: '0612345678')

      10.times do |index|
        get '/spot_hit/stop', params: { numero: '0612345678', id: "stop-#{index}", date: Time.zone.now.to_i }, headers: { 'REMOTE_ADDR' => spot_hit_ip }
      end

      expect(response).to have_http_status(:ok)
      expect(Events::TextMessage.where(related: parent, body: 'STOP').count).to eq(10)
    end

    it 'traite 10 données RCS dans la même seconde' do
      statuses = []

      expect do
        10.times { statuses << post_rcs_data(ip: spot_hit_ip) }
      end.to have_enqueued_job(Events::TextMessage::ProcessRcsDataJob).exactly(10).times

      expect(statuses).to all(eq(200))
    end
  end

  context 'avec une liste d’adresses remplie' do
    before { with_webhook_ips(spot_hit_ip) }

    it 'accepte et met en traitement une rafale de 40 notifications RCS depuis une adresse de la liste' do
      statuses = []

      expect do
        40.times { statuses << post_rcs_data(ip: spot_hit_ip) }
      end.to have_enqueued_job(Events::TextMessage::ProcessRcsDataJob).exactly(40).times

      expect(statuses).to all(eq(200))
      expect(Rollbar).not_to have_received(:error)
    end

    it 'plafonne une adresse hors liste à 3 requêtes par seconde et journalise chaque refus' do
      allow(Rails.logger).to receive(:warn)
      statuses = []

      expect do
        40.times { statuses << post_rcs_data(ip: '203.0.113.7') }
      end.to have_enqueued_job(Events::TextMessage::ProcessRcsDataJob).exactly(3).times

      expect(statuses.first(3)).to all(eq(200))
      expect(statuses.drop(3)).to all(eq(429))
      expect(Rails.logger).to have_received(:warn)
        .with('[rack-attack] throttled rule=limit webhooks path=/spot_hit/rcs_data ip=203.0.113.7').exactly(37).times
    end

    it 'laisse passer une adresse hors liste au seuil exact de 3 requêtes' do
      statuses = Array.new(3) { post_rcs_data(ip: '203.0.113.7') }

      expect(statuses).to all(eq(200))
      expect(Rollbar).not_to have_received(:error)
    end
  end

  describe 'alerte Rollbar' do
    before { with_webhook_ips(spot_hit_ip) }

    it 'lève une alerte avec le chemin et l’adresse au premier refus' do
      4.times { post_rcs_data(ip: '203.0.113.7') }

      expect(Rollbar).to have_received(:error).with('Rack::Attack limit webhooks', path: '/spot_hit/rcs_data', ip: '203.0.113.7')
    end

    it 'ne lève qu’une alerte pour une rafale refusée' do
      statuses = Array.new(40) { post_rcs_data(ip: '203.0.113.7') }

      expect(statuses.count(429)).to eq(37)
      expect(Rollbar).to have_received(:error).with('Rack::Attack limit webhooks', path: '/spot_hit/rcs_data', ip: '203.0.113.7').once
    end

    it 'lève une nouvelle alerte pour la même adresse après une heure' do
      4.times { post_rcs_data(ip: '203.0.113.7') }

      travel_to Time.zone.local(2026, 12, 10, 10, 59, 59)
      4.times { post_rcs_data(ip: '203.0.113.7') }

      expect(Rollbar).to have_received(:error).once

      travel_to Time.zone.local(2026, 12, 10, 11, 0, 1)
      4.times { post_rcs_data(ip: '203.0.113.7') }

      expect(Rollbar).to have_received(:error).with('Rack::Attack limit webhooks', path: '/spot_hit/rcs_data', ip: '203.0.113.7').twice
    end

    it 'ne lève pas de nouvelle alerte moins d’une heure après la précédente, même après l’heure pile' do
      travel_to Time.zone.local(2026, 12, 10, 10, 30)
      4.times { post_rcs_data(ip: '203.0.113.7') }

      travel_to Time.zone.local(2026, 12, 10, 11, 0, 1)
      4.times { post_rcs_data(ip: '203.0.113.7') }

      expect(Rollbar).to have_received(:error).once
    end

    it 'lève une alerte par adresse refusée' do
      5.times { post_rcs_data(ip: '203.0.113.7') }
      5.times { post_rcs_data(ip: '198.51.100.9') }

      expect(Rollbar).to have_received(:error).with('Rack::Attack limit webhooks', path: '/spot_hit/rcs_data', ip: '203.0.113.7').once
      expect(Rollbar).to have_received(:error).with('Rack::Attack limit webhooks', path: '/spot_hit/rcs_data', ip: '198.51.100.9').once
    end
  end

  context 'avec une liste d’adresses faite seulement d’espaces' do
    it 'ne plafonne pas Spot-Hit' do
      with_webhook_ips(' , ')

      statuses = Array.new(10) { post_rcs_data(ip: spot_hit_ip) }

      expect(statuses).to all(eq(200))
    end
  end

  context 'avec une liste d’adresses écrite avec des espaces' do
    it 'traite 10 STOP SMS dans la même seconde depuis la seconde adresse de la liste' do
      with_webhook_ips('194.165.15.254, 194.165.15.255')
      parent = FactoryBot.create(:parent, phone_number: '0612345678')
      statuses = []

      10.times do |index|
        get '/spot_hit/stop', params: { numero: '0612345678', id: "stop-#{index}", date: Time.zone.now.to_i }, headers: { 'REMOTE_ADDR' => '194.165.15.255' }
        statuses << response.status
      end

      expect(statuses).to all(eq(200))
      expect(Events::TextMessage.where(related: parent, body: 'STOP').count).to eq(10)
      expect(Rollbar).not_to have_received(:error)
    end
  end

  describe 'plafonds de connexion et de double authentification' do
    def post_login(index:)
      post '/admin/login', params: { admin_user: { email: "user#{index}@example.com", password: 'wrong-password' } }, headers: { 'REMOTE_ADDR' => spot_hit_ip }
    end

    def post_two_factor_code
      post '/admin/two_factor/verify', params: { otp_code: '000000' }, headers: { 'REMOTE_ADDR' => spot_hit_ip }
    end

    it 'refuse la 16e connexion en 60 secondes avec une liste vide' do
      with_webhook_ips('')

      16.times { |index| post_login(index: index) }

      expect(response).to have_http_status(:too_many_requests)
    end

    it 'refuse la 11e saisie du code de double authentification en 60 secondes avec une liste vide' do
      with_webhook_ips('')

      11.times { post_two_factor_code }

      expect(response).to have_http_status(:too_many_requests)
    end

    it 'refuse la 16e connexion en 60 secondes depuis une adresse de la liste' do
      with_webhook_ips(spot_hit_ip)

      16.times { |index| post_login(index: index) }

      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
