require 'rails_helper'

RSpec.describe Event::ReconcileSmsCampaignStatusesService do
  let(:campaign_id) { '245174' }
  let(:parent1) { FactoryBot.create(:parent, phone_number: '+33612345678') }
  let(:parent2) { FactoryBot.create(:parent, phone_number: '+33687654321') }

  let!(:message1) do
    FactoryBot.create(:text_message, related: parent1, spot_hit_message_id: campaign_id, spot_hit_status: 0)
  end
  let!(:message2) do
    FactoryBot.create(:text_message, related: parent2, spot_hit_message_id: campaign_id, spot_hit_status: 0)
  end

  subject(:service) { described_class.new(campaign_id: campaign_id).call }

  before { allow(Rollbar).to receive(:error) }

  def stub_dlr(status:, body:, content_type: 'application/json')
    stub_request(:post, 'https://www.spot-hit.fr/api/dlr')
      .with(body: hash_including('id' => campaign_id))
      .to_return(status: status, body: body, headers: { 'Content-Type' => content_type })
  end

  def receipt(phone_number, status)
    [phone_number, status, 1_787_221_817, 1_787_221_826, 0, campaign_id.to_i, '', '']
  end

  # Format réel observé en production (Rollbar du 21/08/2026) : un tableau de
  # reçus `[numéro, statut, envoyé_le, reçu_le, ..., campagne, ...]`.
  context 'when the DLR endpoint returns the receipts as an array of receipts' do
    let!(:dlr) { stub_dlr(status: 200, body: [receipt(parent1.phone_number, 1), receipt(parent2.phone_number, 2)].to_json) }

    it 'updates each message with its receipt status' do
      service

      expect(message1.reload.spot_hit_status).to eq(1)
      expect(message2.reload.spot_hit_status).to eq(2)
    end

    it 'calls the DLR API once for the whole campaign' do
      service

      expect(dlr).to have_been_requested.once
    end

    it 'does not report anything to Rollbar' do
      service

      expect(Rollbar).not_to have_received(:error)
    end
  end

  context 'when the DLR endpoint returns the receipts as an object keyed by phone number' do
    before { stub_dlr(status: 200, body: { parent1.phone_number => 1, parent2.phone_number => 2 }.to_json) }

    it 'updates each message with its receipt status' do
      service

      expect(message1.reload.spot_hit_status).to eq(1)
      expect(message2.reload.spot_hit_status).to eq(2)
    end
  end

  it 'matches a receipt number given in national format' do
    stub_dlr(status: 200, body: [receipt('0612345678', 1)].to_json)

    service

    expect(message1.reload.spot_hit_status).to eq(1)
  end

  it 'keeps a status more advanced than the receipt' do
    message1.update!(spot_hit_status: 1)
    stub_dlr(status: 200, body: [receipt(parent1.phone_number, 2)].to_json)

    service

    expect(message1.reload.spot_hit_status).to eq(1)
  end

  # Un numéro absent des reçus n'est pas un échec avéré : le marquer « Échec »
  # poserait à tort le tag echec-sms sur l'enfant.
  it 'leaves untouched a recipient missing from the receipts' do
    stub_dlr(status: 200, body: [receipt(parent1.phone_number, 1)].to_json)

    service

    expect(message2.reload.spot_hit_status).to eq(0)
  end

  it 'leaves an incoming message sharing the campaign id untouched' do
    incoming = FactoryBot.create(:text_message, related: parent1, spot_hit_message_id: campaign_id, spot_hit_status: 1, originated_by_app: false)
    stub_dlr(status: 200, body: [receipt(parent1.phone_number, 4)].to_json)

    service

    expect(incoming.reload.spot_hit_status).to eq(1)
  end

  context 'when the DLR endpoint returns a non-JSON body' do
    before { stub_dlr(status: 502, body: 'error', content_type: 'text/html') }

    it 'leaves every status untouched and reports the incident' do
      expect { service }.not_to raise_error

      expect(message1.reload.spot_hit_status).to eq(0)
      expect(message2.reload.spot_hit_status).to eq(0)
      expect(Rollbar).to have_received(:error).with(
        'Event::ReconcileSmsCampaignStatusesService: réponse DLR inexploitable',
        hash_including(campaign_id: campaign_id)
      )
    end
  end

  [
    ['a JSON error payload', { 'erreurs' => { '1' => 'Clé API invalide' } }.to_json],
    ['an empty JSON object', '{}'],
    ['an empty JSON array', '[]']
  ].each do |label, body|
    context "when the DLR endpoint returns #{label}" do
      before { stub_dlr(status: 200, body: body) }

      it 'leaves every status untouched and reports the incident' do
        service

        expect(message1.reload.spot_hit_status).to eq(0)
        expect(message2.reload.spot_hit_status).to eq(0)
        expect(Rollbar).to have_received(:error).with(
          'Event::ReconcileSmsCampaignStatusesService: réponse DLR inexploitable',
          hash_including(campaign_id: campaign_id)
        )
      end
    end
  end
end
