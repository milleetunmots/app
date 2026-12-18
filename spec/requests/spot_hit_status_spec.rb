require 'rails_helper'

RSpec.describe 'EventsController#update_status', type: :request do
  let(:path) { '/spot_hit/status' }

  # Query string telle que Spot Hit l'envoie en prod : numéro E.164, « + » encodé en %2B.
  it 'enqueues the status update with the decoded recipient number' do
    expect do
      get "#{path}?id_message=245174&numero=%2B33612345678&statut=1&id_accuse=9876"
    end.to have_enqueued_job(Events::TextMessage::UpdateTextMessageStatusJob).with('245174', '1', '+33612345678')

    expect(response).to have_http_status(:ok)
  end

  # Les events naissent « En attente » : cet accusé ne changerait rien.
  it 'acknowledges a pending status without enqueuing anything' do
    expect do
      get "#{path}?id_message=245174&numero=%2B33612345678&statut=0"
    end.not_to have_enqueued_job(Events::TextMessage::UpdateTextMessageStatusJob)

    expect(response).to have_http_status(:ok)
  end
end
