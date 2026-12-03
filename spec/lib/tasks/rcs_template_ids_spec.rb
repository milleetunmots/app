require 'rails_helper'
require 'rake'
require 'csv'

RSpec.describe 'rcs:template_ids' do
  before(:all) do
    Rake.application.rake_require('tasks/rcs_template_ids', [Rails.root.join('lib').to_s])
    Rake::Task.define_task(:environment)
  end

  def csv_file(rows)
    file = Tempfile.new(['rcs_template_ids', '.csv'])
    CSV.open(file.path, 'w') do |csv|
      csv << %w[bundle_id key bundle_name message_index rcs_media_id]
      rows.each { |row| csv << row }
    end
    file
  end

  def with_rcs_single_text
    previous = ENV.fetch('RCS_SINGLE_TEXT_ENABLED', nil)
    ENV['RCS_SINGLE_TEXT_ENABLED'] = 'true'
    yield
  ensure
    previous.nil? ? ENV.delete('RCS_SINGLE_TEXT_ENABLED') : ENV['RCS_SINGLE_TEXT_ENABLED'] = previous
  end

  def spot_hit_campaigns
    WebMock::RequestRegistry.instance.requested_signatures.hash.keys
                            .select { |signature| signature.uri.path.start_with?('/api/envoyer/') }
                            .map { |signature| Rack::Utils.parse_nested_query(signature.body).merge('endpoint' => signature.uri.path) }
  end

  describe 'rcs:export_template_ids' do
    let(:task) { Rake::Task['rcs:export_template_ids'] }

    before { task.reenable }

    it 'écrit un modèle texte par ligne, avec de quoi retrouver son trio' do
      automatic = FactoryBot.create(:media_text_messages_bundle, name: 'Fin du programme', key: 'fin_programme', body2: nil, body3: nil, rcs_media1_id: 4521, rcs_text_template1: true)
      FactoryBot.create(:media_text_messages_bundle, key: 'avec_carte', rcs_media1_id: 3310, rcs_text_template1: false)
      file = Tempfile.new(['export', '.csv'])

      expect { task.invoke(file.path) }.to output(/1 template id\(s\) exported/).to_stdout

      expect(CSV.read(file.path, headers: true).map(&:to_h)).to eq(
        [{ 'bundle_id' => automatic.id.to_s, 'key' => 'fin_programme', 'bundle_name' => 'Fin du programme', 'message_index' => '1', 'rcs_media_id' => '4521' }]
      )
    end
  end

  describe 'rcs:import_template_ids' do
    let(:task) { Rake::Task['rcs:import_template_ids'] }

    before { task.reenable }

    it "pose l'identifiant sur le trio de module retrouvé par son id et son nom" do
      bundle = FactoryBot.create(:media_text_messages_bundle, name: 'ModuleLecture-niveau1-semaine1/5', body2: nil, body3: nil)
      file = csv_file([[bundle.id, nil, 'ModuleLecture-niveau1-semaine1/5', 1, 1_239_600]])

      expect { task.invoke(file.path) }.to output(/Imported: 1.*Skipped: 0/m).to_stdout

      expect(bundle.reload).to have_attributes(rcs_media1_id: 1_239_600, rcs_text_template1: true)
    end

    it 'retrouve un trio automatique par sa clé, même si son id diffère' do
      bundle = FactoryBot.create(:media_text_messages_bundle, name: 'Fin du programme', key: 'fin_programme', body2: nil, body3: nil)
      file = csv_file([[bundle.id + 1000, 'fin_programme', 'Fin du programme', 1, 1_239_601]])

      expect { task.invoke(file.path) }.to output(/Imported: 1/).to_stdout

      expect(bundle.reload).to have_attributes(rcs_media1_id: 1_239_601, rcs_text_template1: true)
    end

    it "ne remplace pas le modèle d'un message qui en a déjà un" do
      bundle = FactoryBot.create(:media_text_messages_bundle, body2: nil, body3: nil, rcs_media1_id: 4521, rcs_text_template1: true)
      file = csv_file([[bundle.id, nil, bundle.name, 1, 1_239_602]])

      expect { task.invoke(file.path) }.to output(/already has template 4521.*Imported: 0.*Skipped: 1/m).to_stdout

      expect(bundle.reload.rcs_media1_id).to eq(4521)
    end

    it "ignore une ligne dont le trio a changé de nom ou n'existe plus" do
      renamed = FactoryBot.create(:media_text_messages_bundle, name: 'Nouveau nom', body2: nil, body3: nil)
      file = csv_file([[renamed.id, nil, 'Ancien nom', 1, 1_239_603], [renamed.id + 1000, nil, 'Disparu', 1, 1_239_604]])

      expect { task.invoke(file.path) }.to output(/bundle not found.*bundle not found.*Imported: 0.*Skipped: 2/m).to_stdout

      expect(renamed.reload.rcs_media1_id).to be_nil
    end

    it 'ignore un message devenu vide ou qui a désormais une image' do
      emptied = FactoryBot.create(:media_text_messages_bundle, body2: '', body3: nil)
      with_image = FactoryBot.create(:media_text_messages_bundle, body2: nil, body3: nil, image1_id: FactoryBot.create(:media_image).id)
      file = csv_file([[emptied.id, nil, emptied.name, 2, 1_239_605], [with_image.id, nil, with_image.name, 1, 1_239_606]])

      expect { task.invoke(file.path) }.to output(/message is empty.*message has an image.*Imported: 0.*Skipped: 2/m).to_stdout

      expect(emptied.reload.rcs_media2_id).to be_nil
      expect(with_image.reload.rcs_media1_id).to be_nil
    end

    context 'avec un message de Module qui contient le lien brut du chatbot lecture' do
      def reading_module(body2: 'Lisez ensemble ce soir. https://form.typeform.com/to/hTGg3duy#st=xxxxx')
        FactoryBot.create(:media_text_messages_bundle, name: 'ModuleLectureinteractive-semaine3', body1: 'Bonjour !', body2: body2, body3: nil)
      end

      def reading_chatbot_url
        'https://wr1q9w7z4ro.typeform.com/to/hTGg3duy'
      end

      it "remplace l'adresse par {URL}, pose le média du chatbot en lien et rattache le modèle du fichier" do
        chatbot = FactoryBot.create(:media_video, name: 'BT7 - Chatbot Lecture', url: reading_chatbot_url)
        bundle = reading_module
        file = csv_file([[bundle.id, nil, bundle.name, 2, 1_239_607]])

        task.invoke(file.path)

        expect(bundle.reload).to have_attributes(body2: 'Lisez ensemble ce soir. {URL}', link2_id: chatbot.id, rcs_media2_id: 1_239_607)
        expect(Medium.where(url: reading_chatbot_url).count).to eq(1)
      end

      it "crée le média du chatbot quand il n'existe pas et le pose en lien" do
        bundle = reading_module
        file = csv_file([[bundle.id, nil, bundle.name, 2, 1_239_608]])

        task.invoke(file.path)

        chatbot = Medium.find_by!(url: reading_chatbot_url)
        expect(chatbot.name).to eq('BT7 - Chatbot Lecture')
        expect(Medium.where(url: reading_chatbot_url).count).to eq(1)
        expect(bundle.reload).to have_attributes(body2: 'Lisez ensemble ce soir. {URL}', link2_id: chatbot.id, rcs_media2_id: 1_239_608)
      end

      it 'réécrit le message même quand le fichier ne contient pas sa ligne, sans lui rattacher de modèle' do
        bundle = reading_module

        task.invoke(csv_file([]).path)

        expect(bundle.reload).to have_attributes(body2: 'Lisez ensemble ce soir. {URL}', link2_id: Medium.find_by!(url: reading_chatbot_url).id, rcs_media2_id: nil)
      end

      it 'ne touche pas un message déjà réécrit' do
        chatbot = FactoryBot.create(:media_video, name: 'BT7 - Chatbot Lecture', url: reading_chatbot_url)
        bundle = reading_module(body2: 'Lisez ensemble ce soir. {URL}')
        bundle.update!(link2: chatbot)

        expect { task.invoke(csv_file([]).path) }.not_to(change { bundle.reload.attributes.slice('body2', 'link2_id', 'updated_at') })
      end

      it 'ne touche pas un message sans lien Typeform et lui rattache le modèle du fichier' do
        bundle = FactoryBot.create(:media_text_messages_bundle, name: 'ModuleLectureinteractive-semaine1', body1: 'Chantez une comptine.', body2: nil, body3: nil)

        task.invoke(csv_file([[bundle.id, nil, bundle.name, 1, 1_239_609]]).path)

        expect(bundle.reload).to have_attributes(body1: 'Chantez une comptine.', link1_id: nil, rcs_media1_id: 1_239_609)
      end

      it "ne touche pas un message avec image et n'appelle pas Spot-Hit" do
        body = 'Regardez cette image. https://form.typeform.com/to/hTGg3duy#st=xxxxx'
        bundle = FactoryBot.create(:media_text_messages_bundle, name: 'ModuleLecture-niveau1-semaine4/5', body1: 'Bonjour !', body2: body, body3: nil)
        bundle.update_columns(image2_id: FactoryBot.create(:media_image).id, rcs_media2_id: 1_117_390, rcs_text_template2: false)
        WebMock::RequestRegistry.instance.reset!

        task.invoke(csv_file([]).path)

        expect(bundle.reload).to have_attributes(body2: body, link2_id: nil, rcs_media2_id: 1_117_390)
        expect(WebMock).not_to have_requested(:any, /spot-hit\.fr/)
      end

      it 'envoie le lien court de la famille au lieu de « child_support_id=xxxxx » une fois le message réécrit' do
        body = "Racontez-nous comment s'est passée la lecture de ce soir avec votre enfant, et découvrez une nouvelle histoire à " \
               'partager : https://form.typeform.com/to/hTGg3duy#child_support_id=xxxxx'
        bundle = FactoryBot.create(:media_text_messages_bundle, name: 'ModuleLectureinteractive-semaine2', body1: body, body2: nil, body3: nil)
        child = FactoryBot.create(:child, group: FactoryBot.create(:group), group_status: 'active')
        task.invoke(csv_file([[bundle.id, nil, bundle.name, 1, 1_239_610]]).path)
        bundle.reload
        WebMock::RequestRegistry.instance.reset!

        with_rcs_single_text do
          ProgramMessageService.new(Time.zone.tomorrow.strftime('%d-%m-%Y'), '12:30', ["parent.#{child.parent1_id}"],
                                    bundle.body1, bundle.rcs_media_id_to_send(1), bundle.redirection_target_id(1)).call
        end

        campaign = spot_hit_campaigns.find { |request| request['endpoint'] == '/api/envoyer/rcs' }
        expect(campaign.to_s).not_to include('xxxxx')
        expect(campaign['rcs_basic_message']).to end_with('{URL}')
        expect(campaign['custom_list_with_data'].values.first['URL']).to match(%r{/r/\d+/\h+\z})
      end
    end
  end
end
