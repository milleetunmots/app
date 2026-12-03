require 'rails_helper'

RSpec.describe 'Synchronisation des modèles Spot-Hit depuis ActiveAdmin', type: :request do
  before do
    sign_in FactoryBot.create(:admin_user, user_role: 'super_admin')
    allow(Media::SyncRcsModelsJob).to receive(:perform_later)
  end

  let(:bundle) { FactoryBot.create(:media_text_messages_bundle, name: 'Thème', body1: 'Bonjour !', body2: 'À demain !', body3: nil) }

  it 'lance la synchronisation des messages modifiés quand un trio est enregistré' do
    put "/admin/media_text_messages_bundles/#{bundle.id}",
        params: { media_text_messages_bundle: { name: 'Thème', body1: 'Bonjour !', body2: 'À ce soir !' } }

    expect(Media::SyncRcsModelsJob).to have_received(:perform_later).with(bundle.id, [2])
  end

  it 'lance la synchronisation de tous les messages du trio dupliqué' do
    get "/admin/media_text_messages_bundles/#{bundle.id}/duplicate"

    copy = Media::TextMessagesBundle.where.not(id: bundle.id).last
    expect(Media::SyncRcsModelsJob).to have_received(:perform_later).with(copy.id, [1, 2, 3])
  end

  it "lance la synchronisation de tous les messages d'un brouillon publié" do
    bundle.draft

    put "/admin/media_text_messages_bundle_drafts/#{bundle.id}/undraft"

    expect(Media::SyncRcsModelsJob).to have_received(:perform_later).with(bundle.id, [1, 2, 3])
  end

  it "met à jour la carte d'un message avec image avec un bouton vers le lien, sans l'adresse dans le texte, quand l'équipe pose {URL}" do
    allow(Media::SyncRcsModelsJob).to receive(:perform_later) { |bundle_id, indexes| Media::SyncRcsModelsJob.perform_now(bundle_id, indexes) }
    stub_request(:post, 'https://www.spot-hit.fr/api/rcs/model/modify')
      .to_return(status: 200, body: { success: true, id: 1_117_336 }.to_json, headers: { 'Content-Type' => 'application/json' })
    chatbot = FactoryBot.create(:media_video, name: 'BT7 - Chatbot Lecture', url: 'https://wr1q9w7z4ro.typeform.com/to/hTGg3duy')
    card = FactoryBot.create(:media_text_messages_bundle, name: 'ModuleLectureinteractive1-semaine2', body2: nil, body3: nil,
                                                          body1: 'Racontez-nous la lecture : https://form.typeform.com/to/hTGg3duy#child_support_id=xxxxx')
    card.update_columns(image1_id: FactoryBot.create(:media_image).id, rcs_media1_id: 1_117_336, rcs_text_template1: false)

    put "/admin/media_text_messages_bundles/#{card.id}",
        params: { media_text_messages_bundle: { name: card.name, body1: 'Racontez-nous la lecture : {URL}', link1_id: chatbot.id } }

    modification = WebMock::RequestRegistry.instance.requested_signatures.hash.keys.find { |request| request.uri.path == '/api/rcs/model/modify' }
    form_field = ->(name) { modification.body.b[/name="#{name}"\r\n\r\n(.*?)\r\n/m, 1].force_encoding('UTF-8') }
    expect(form_field.call('id')).to eq('1117336')
    model = JSON.parse(form_field.call('model'))
    expect(model.dig('content', 'card', 'buttons')).to eq([{ 'type' => 'url', 'caption' => 'Cliquez ici', 'url' => '{URL}' }])
    expect(model.dig('content', 'card', 'text')).not_to include('{URL}', 'typeform.com')
    expect(card.reload.rcs_media1_id).to eq(1_117_336)
  end

  it 'ne lance rien quand un trio est remis en brouillon' do
    put "/admin/media_text_messages_bundles/#{bundle.id}/draft", params: { task: { title: '' } }

    expect(Media::SyncRcsModelsJob).not_to have_received(:perform_later)
  end
end
