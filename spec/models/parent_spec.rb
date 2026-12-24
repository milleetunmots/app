# == Schema Information
#
# Table name: parents
#
#  id                                  :bigint           not null, primary key
#  address                             :string           not null
#  address_supplement                  :string
#  aircall_datas                       :jsonb
#  book_delivery_location              :string
#  book_delivery_organisation_name     :string
#  calendly_booking_urls               :jsonb
#  calendly_initial_booking_dates      :jsonb
#  calendly_last_booking_dates         :jsonb
#  calendly_one_off_event_type_uris    :jsonb
#  city_name                           :string           not null
#  degree                              :string
#  degree_country_at_registration      :string
#  degree_in_france                    :boolean
#  degree_level_at_registration        :string
#  discarded_at                        :datetime
#  email                               :string
#  family_followed                     :boolean          default(FALSE)
#  first_name                          :string           not null
#  follow_us_on_whatsapp               :boolean
#  gender                              :string           not null
#  is_ambassador                       :boolean
#  is_ambassador_detail                :text
#  is_excluded_from_workshop           :boolean          default(FALSE)
#  job                                 :string
#  last_name                           :string           not null
#  latitude                            :float
#  letterbox_name                      :string
#  longitude                           :float
#  mid_term_rate                       :integer
#  mid_term_reaction                   :string
#  mid_term_speech                     :text
#  phone_number                        :string           not null
#  phone_number_national               :string
#  postal_code                         :string           not null
#  preferred_channel                   :string
#  present_on_whatsapp                 :boolean
#  redirection_unique_visit_rate       :float
#  redirection_url_unique_visits_count :integer
#  redirection_url_visits_count        :integer
#  redirection_urls_count              :integer
#  redirection_visit_rate              :float
#  security_code                       :string
#  security_token                      :string
#  terms_accepted_at                   :datetime
#  created_at                          :datetime         not null
#  updated_at                          :datetime         not null
#  aircall_id                          :string
#
# Indexes
#
#  index_parents_on_address                 (address)
#  index_parents_on_city_name               (city_name)
#  index_parents_on_discarded_at            (discarded_at)
#  index_parents_on_email                   (email)
#  index_parents_on_first_name              (first_name)
#  index_parents_on_gender                  (gender)
#  index_parents_on_is_ambassador           (is_ambassador)
#  index_parents_on_job                     (job)
#  index_parents_on_last_name               (last_name)
#  index_parents_on_latitude_and_longitude  (latitude,longitude)
#  index_parents_on_phone_number            (phone_number)
#  index_parents_on_phone_number_national   (phone_number_national)
#  index_parents_on_postal_code             (postal_code)
#

require "rails_helper"

RSpec.describe Parent, type: :model do
  subject { FactoryBot.create(:parent, email: Faker::Internet.email) }

  describe "#gender" do
    it "is required" do
      subject.gender = nil

      expect(subject).to_not be_valid
    end

    it "is included in GENDERS" do
      subject.gender = "x"

      expect(subject).to_not be_valid
    end
  end

  describe "#first_name" do
    it "is required" do
      subject.first_name = nil

      expect(subject).to_not be_valid
    end
  end

  describe "#last_name" do
    it "is required" do
      subject.last_name = nil

      expect(subject).to_not be_valid
    end
  end

  describe "names formatting" do
    it "capitalizes the first name and upcases the last name on save" do
      subject.update! first_name: "  jean-pierre ", last_name: " éloïse dupont "

      expect(subject.first_name).to eq "Jean-Pierre"
      expect(subject.last_name).to eq "ÉLOÏSE DUPONT"
    end
  end

  describe "#address" do
    it "is required" do
      subject.address = nil

      expect(subject).to_not be_valid
    end
  end

  describe "#city_name" do
    it "is required" do
      subject.city_name = nil

      expect(subject).to_not be_valid
    end
  end

  describe "#postal_code" do
    it "is required" do
      subject.postal_code = nil

      expect(subject).to_not be_valid
    end
  end

  describe "#phone_number" do
    it "is required" do
      subject.phone_number = nil

      expect(subject).to_not be_valid
    end
  end

  describe "#terms_accepted_at" do
    it "is required" do
      subject.terms_accepted_at = nil

      expect(subject).to_not be_valid
    end
  end

  describe "#update_counters!" do
    context "if the parent doesn't have redirections urls, set" do
      it "redirection_url_unique_visits_count to 0" do
        subject.update_counters!

        expect(subject.redirection_url_unique_visits_count).to eq 0
      end

      it "redirection_unique_visit_rate to 0" do
        subject.update_counters!

        expect(subject.redirection_unique_visit_rate).to eq 0
      end

      it "redirection_url_visits_count to 0" do
        subject.update_counters!

        expect(subject.redirection_url_visits_count).to eq 0
      end

      it "redirection_visit_rate to 0" do
        subject.update_counters!

        expect(subject.redirection_visit_rate).to eq 0
      end
    end

    # context "if the parent have redirections urls, set" do
    #   let(:first_child) { FactoryBot.create(:child, parent1: subject) }
    #   let(:second_child) { FactoryBot.create(:child, parent1: subject) }
    #   let(:first_redirection_url) { FactoryBot.create(:redirection_url, child: first_child, parent: subject) }
    #   let(:second_redirection_url) { FactoryBot.create(:redirection_url, child: second_child, parent: subject) }
    #
    #   it "redirection_url_unique_visits_count to number of urls the parents visited" do
    #     first_redirection_url.update! redirection_url_visits_count: 2
    #     second_redirection_url.update! redirection_url_visits_count: 1
    #     subject.update_counters!
    #
    #     expect(subject.redirection_url_unique_visits_count).to eq 2
    #   end
    #
    #   it "redirection_url_visits_count to sum of redirection_url_visits_count" do
    #     first_redirection_url.update! redirection_url_visits_count: 2
    #     second_redirection_url.update! redirection_url_visits_count: 5
    #     subject.update_counters!
    #
    #     expect(subject.redirection_url_visits_count).to eq 7
    #   end
    #
    #   it "redirection_unique_visit_rate to ratio redirection_url_unique_visits_count / redirection_urls_count" do
    #     first_redirection_url.update! redirection_url_visits_count: 2
    #     second_redirection_url.update! redirection_url_visits_count: 0
    #     subject.update_counters!
    #
    #     expect(subject.redirection_unique_visit_rate).to eq 0.5
    #   end
    #
    #   it "redirection_visit_rate to ratio redirection_url_visits_count / redirection_urls_count" do
    #     first_redirection_url.update! redirection_url_visits_count: 2
    #     second_redirection_url.update! redirection_url_visits_count: 3
    #     subject.update_counters!
    #
    #     expect(subject.redirection_visit_rate).to eq 5 / 2.to_f
    #   end
    # end
  end

  describe "#duplicate_of?(another_parent)" do
    let(:another_parent) { FactoryBot.build(:parent, first_name: subject.first_name, last_name: subject.last_name, phone_number: subject.phone_number) }

    context "returns true if another_parent is a double of the current parent" do
      it { expect(subject.duplicate_of?(another_parent)).to be_truthy }
    end
  end

  describe "#only_duplicated_children_with?(another_parent)" do
    let!(:first_child) { FactoryBot.create(:child, parent1: subject) }
    let!(:second_child) { FactoryBot.create(:child, parent1: subject) }
    let!(:second_parent) { FactoryBot.create(:parent) }
    let!(:third_child) { FactoryBot.create(:child, first_name: first_child.first_name, last_name: first_child.last_name, birthdate: first_child.birthdate, parent1: second_parent) }
    let!(:fourth_child) { FactoryBot.create(:child, first_name: second_child.first_name, last_name: second_child.last_name, birthdate: second_child.birthdate, parent1: second_parent) }
    let(:third_parent) { FactoryBot.build(:parent) }
    let(:fifth_child) { FactoryBot.build(:child, parent1: third_parent) }
    let(:sixth_child) { FactoryBot.build(:child, parent1: third_parent) }

    context "returns true if another_parent has same children than the current parent" do
      it { expect(subject.only_duplicated_children_with?(second_parent)).to be_truthy }
      it { expect(subject.only_duplicated_children_with?(third_parent)).to be_falsey }
    end

  end

  describe ".ok_for_solicitation_is" do
    let(:parent_oui) { FactoryBot.create(:parent) }
    let(:parent_non) { FactoryBot.create(:parent) }
    let(:parent_vide) { FactoryBot.create(:parent) }
    let(:second_parent_non) { FactoryBot.create(:parent) }

    before do
      FactoryBot.create(:child, parent1: parent_oui).child_support.update!(ok_for_solicitation: true)
      FactoryBot.create(:child, parent1: parent_non, parent2: second_parent_non).child_support.update!(ok_for_solicitation: false)
      FactoryBot.create(:child, parent1: parent_vide)
    end

    it "retourne les parents dont la fiche est à Oui" do
      expect(Parent.ok_for_solicitation_is("yes")).to contain_exactly(parent_oui)
    end

    it "retourne le parent 1 et le parent 2 dont la fiche est à Non" do
      expect(Parent.ok_for_solicitation_is("no")).to contain_exactly(parent_non, second_parent_non)
    end

    it "retourne les parents dont la fiche est vide" do
      resultat = Parent.ok_for_solicitation_is("empty")

      expect(resultat).to include(parent_vide)
      expect(resultat).not_to include(parent_oui, parent_non)
    end

    it "ne retourne chaque parent qu'une fois" do
      FactoryBot.create(:child, parent1: parent_non).child_support.update!(ok_for_solicitation: false)

      expect(Parent.ok_for_solicitation_is("no").to_a.count(parent_non)).to eq(1)
    end

    it "ne retourne aucun parent pour une valeur inconnue" do
      expect(Parent.ok_for_solicitation_is("peut-être")).to be_empty
    end
  end

  describe 'changement de numéro et case « contacter parent 2 »' do
    context 'quand le parent 1 prend le numéro du parent 2' do
      it 'décoche la case pour tous les enfants du couple' do
        alex = FactoryBot.create(:parent, phone_number: '0611111111')
        sam = FactoryBot.create(:parent, phone_number: '0612345678')
        children = FactoryBot.create_list(:child, 3, parent1: alex, parent2: sam, should_contact_parent2: true)

        alex.update!(phone_number: '06 12 34 56 78')

        expect(children.map { |child| child.reload.should_contact_parent2 }).to eq([false, false, false])
      end
    end

    context 'quand le parent 2 prend le numéro du parent 1' do
      it 'décoche la case' do
        alex = FactoryBot.create(:parent, phone_number: '0612345678')
        sam = FactoryBot.create(:parent, phone_number: '0611111111')
        child = FactoryBot.create(:child, parent1: alex, parent2: sam, should_contact_parent2: true)

        sam.update!(phone_number: '06 12 34 56 78')

        expect(child.reload.should_contact_parent2).to be false
      end
    end

    context 'quand les deux numéros redeviennent différents' do
      it 'ne recoche pas la case' do
        alex = FactoryBot.create(:parent, phone_number: '0612345678')
        sam = FactoryBot.create(:parent, phone_number: '0612345678')
        child = FactoryBot.create(:child, parent1: alex, parent2: sam, should_contact_parent2: true)

        sam.update!(phone_number: '06 11 11 11 11')

        expect(child.reload.should_contact_parent2).to be false
      end
    end
  end
end
