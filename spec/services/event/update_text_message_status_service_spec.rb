require 'rails_helper'

RSpec.describe Event::UpdateTextMessageStatusService do
  let(:campaign_id) { '245174' }
  let(:parent1) { FactoryBot.create(:parent, phone_number: '+33612345678') }
  let(:parent2) { FactoryBot.create(:parent, phone_number: '+33687654321') }

  let!(:message1) do
    FactoryBot.create(:text_message, related: parent1, spot_hit_message_id: campaign_id, spot_hit_status: 0)
  end
  let!(:message2) do
    FactoryBot.create(:text_message, related: parent2, spot_hit_message_id: campaign_id, spot_hit_status: 0)
  end

  before do
    allow(Rollbar).to receive(:error)
    stub_request(:post, 'https://www.spot-hit.fr/api/dlr')
  end

  def call(status:, phone_number: '+33612345678', message_id: campaign_id)
    described_class.new(message_id_from_spot_hit: message_id, status: status, phone_number: phone_number).call
  end

  # Spot Hit envoie un accusé par destinataire : seul l'event de ce destinataire
  # dans la campagne change, sans relire toute la campagne chez Spot Hit.
  context 'with the recipient phone number' do
    it 'updates only the message of the recipient' do
      call(status: '1')

      expect(message1.reload.spot_hit_status).to eq(1)
      expect(message2.reload.spot_hit_status).to eq(0)
    end

    it 'does not call the Spot Hit DLR API' do
      call(status: '1')

      expect(a_request(:post, 'https://www.spot-hit.fr/api/dlr')).not_to have_been_made
    end

    it 'accepts a national phone number format' do
      call(status: '1', phone_number: '0612345678')

      expect(message1.reload.spot_hit_status).to eq(1)
    end

    it 'updates every parent sharing the number in the campaign' do
      sibling_parent = FactoryBot.create(:parent, phone_number: '+33612345678')
      sibling_message = FactoryBot.create(:text_message, related: sibling_parent, spot_hit_message_id: campaign_id, spot_hit_status: 0)

      call(status: '2')

      expect(message1.reload.spot_hit_status).to eq(2)
      expect(sibling_message.reload.spot_hit_status).to eq(2)
    end

    it 'leaves the messages of another campaign untouched' do
      other_campaign_message = FactoryBot.create(:text_message, related: parent1, spot_hit_message_id: '999', spot_hit_status: 0)

      call(status: '1')

      expect(other_campaign_message.reload.spot_hit_status).to eq(0)
    end

    it 'leaves an incoming message sharing the campaign id untouched' do
      incoming = FactoryBot.create(:text_message, related: parent1, spot_hit_message_id: campaign_id, spot_hit_status: 1, originated_by_app: false)

      call(status: '4')

      expect(incoming.reload.spot_hit_status).to eq(1)
    end

    # Spot Hit ne garantit pas l'ordre d'arrivée des accusés.
    it 'keeps a final status when an older one arrives late' do
      message1.update!(spot_hit_status: 1)

      call(status: '2')

      expect(message1.reload.spot_hit_status).to eq(1)
    end

    it 'moves a sent message to failure' do
      message1.update!(spot_hit_status: 2)

      call(status: '4')

      expect(message1.reload.spot_hit_status).to eq(4)
    end

    it 'reports a status outside the Spot Hit SMS range without touching the message' do
      call(status: '9')

      expect(message1.reload.spot_hit_status).to eq(0)
      expect(Rollbar).to have_received(:error).with('Event::UpdateTextMessageStatusService: statut inconnu', hash_including(status: '9'))
    end

    it 'reports a recipient missing from a campaign sent by the app' do
      call(status: '1', phone_number: '+33600000000')

      expect(Rollbar).to have_received(:error).with('Event::UpdateTextMessageStatusService: destinataire introuvable dans la campagne', hash_including(message_id: campaign_id))
    end

    # Campagnes envoyées depuis l'interface Spot Hit, staging ou local.
    it 'ignores silently a campaign unknown to the app' do
      call(status: '1', message_id: 'unknown')

      expect(Rollbar).not_to have_received(:error)
    end
  end

  context 'without the recipient phone number' do
    it 'updates the message of a single-recipient campaign' do
      message2.destroy!

      call(status: '1', phone_number: nil)

      expect(message1.reload.spot_hit_status).to eq(1)
    end

    # La réconciliation quotidienne rattrape la campagne en un seul appel DLR.
    it 'leaves a multi-recipient campaign to the reconciliation without calling the DLR API' do
      call(status: '1', phone_number: nil)

      expect(message1.reload.spot_hit_status).to eq(0)
      expect(message2.reload.spot_hit_status).to eq(0)
      expect(a_request(:post, 'https://www.spot-hit.fr/api/dlr')).not_to have_been_made
    end
  end
end
