# == Schema Information
#
# Table name: redirection_urls
#
#  id                           :bigint           not null, primary key
#  discarded_at                 :datetime
#  redirection_url_visits_count :integer
#  security_code                :string
#  created_at                   :datetime         not null
#  updated_at                   :datetime         not null
#  child_id                     :bigint
#  parent_id                    :bigint
#  redirection_target_id        :bigint
#
# Indexes
#
#  index_redirection_urls_on_child_id               (child_id)
#  index_redirection_urls_on_discarded_at           (discarded_at)
#  index_redirection_urls_on_parent_id              (parent_id)
#  index_redirection_urls_on_redirection_target_id  (redirection_target_id)
#

require "rails_helper"

RSpec.describe RedirectionUrl, type: :model do
  describe "Validations" do
    context "succeed" do
      it "if minimal attributes are present" do
        expect(FactoryBot.build_stubbed(:redirection_url)).to be_valid
      end
    end

    context "fail" do
      it "if the url doesn't have security code" do
        expect(FactoryBot.build_stubbed(:redirection_url, security_code: nil)).not_to be_valid
      end
    end
  end

  describe '#destination_url' do
    def redirection_url_to(medium_url, child)
      medium = FactoryBot.build(:media_video, url: medium_url)
      FactoryBot.build(:redirection_url, redirection_target: FactoryBot.build(:redirection_target, medium: medium), child: child, parent: child.parent1)
    end

    context 'avec une url ordinaire' do
      it "renvoie l'url du média telle quelle" do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://www.youtube.com/watch?v=abc123', child).destination_url

        expect(url).to eq('https://www.youtube.com/watch?v=abc123')
      end

      it 'ne réencode pas les paramètres déjà encodés' do
        child = FactoryBot.create(:child)
        medium_url = 'https://leseldanslecafe.fr/?lat=47%2C9339567&lng=1%2C9169628&type=Structure&fiche=les-petites-bulles'

        url = redirection_url_to(medium_url, child).destination_url

        expect(url).to eq(medium_url)
      end

      it 'encode une seule fois les accents et les espaces' do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://exemple.fr/page?x=café et thé', child).destination_url

        expect(url).to eq('https://exemple.fr/page?x=caf%C3%A9%20et%20th%C3%A9')
      end

      it "conserve l'ancre" do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://exemple.fr/page?x=1#section', child).destination_url

        expect(url).to eq('https://exemple.fr/page?x=1#section')
      end
    end

    context 'avec une url Bubble' do
      it 'ajoute child_support_id aux paramètres existants' do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://1001mots-app1.bubbleapps.io/version-test/form?lat=47%252C9', child).destination_url

        expect(url).to eq("https://1001mots-app1.bubbleapps.io/version-test/form?lat=47%252C9&child_support_id=#{child.child_support_id}")
      end

      it "ajoute child_support_id quand l'url n'a pas de paramètres" do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://1001mots-app1.bubbleapps.io/form', child).destination_url

        expect(url).to eq("https://1001mots-app1.bubbleapps.io/form?child_support_id=#{child.child_support_id}")
      end
    end

    context 'avec une url form.typeform.com' do
      it 'ajoute le jeton du parent en ancre' do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://form.typeform.com/to/D8uWC8yF', child).destination_url

        expect(url).to eq("https://form.typeform.com/to/D8uWC8yF#st=#{child.parent1.security_token}")
      end

      it 'ne transmet ni parent_id ni child_support_id' do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://form.typeform.com/to/VpPCzGfD', child).destination_url

        expect(url).not_to include('parent_id')
        expect(url).not_to include('child_support_id')
      end

      it "complète l'ancre existante avec le jeton du parent" do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://form.typeform.com/to/abc#source=sms', child).destination_url

        expect(url).to eq("https://form.typeform.com/to/abc#source=sms&st=#{child.parent1.security_token}")
      end
    end

    context 'avec une url Typeform wr1q9w7z4ro' do
      it 'ajoute child_support_id, parent_id et le jeton du parent en ancre' do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://wr1q9w7z4ro.typeform.com/to/hTGg3duy', child).destination_url

        expect(url).to eq("https://wr1q9w7z4ro.typeform.com/to/hTGg3duy#child_support_id=#{child.child_support_id}&parent_id=#{child.parent1.id}&st=#{child.parent1.security_token}")
      end

      it "complète l'ancre existante" do
        child = FactoryBot.create(:child)

        url = redirection_url_to('https://wr1q9w7z4ro.typeform.com/to/abc#source=sms', child).destination_url

        expect(url).to eq("https://wr1q9w7z4ro.typeform.com/to/abc#source=sms&child_support_id=#{child.child_support_id}&parent_id=#{child.parent1.id}&st=#{child.parent1.security_token}")
      end
    end
  end

  describe "with_visits" do
    context "returns" do
      it "redirection urls visited" do
        first_url = FactoryBot.create(:redirection_url, redirection_url_visits: [FactoryBot.create(:redirection_url_visit)] )
        second_url = FactoryBot.create(:redirection_url, redirection_url_visits: [] )
        expect(RedirectionUrl.with_visits).to match_array [first_url]
        expect(RedirectionUrl.with_visits).not_to include second_url
      end
    end
  end
end
