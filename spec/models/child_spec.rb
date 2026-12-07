# == Schema Information
#
# Table name: children
#
#  id                                          :bigint           not null, primary key
#  available_for_workshops                     :boolean          default(FALSE)
#  birthdate                                   :date             not null
#  contact_parent1_unset_for_unassigned_number :boolean          default(FALSE), not null
#  contact_parent2_unset_for_unassigned_number :boolean          default(FALSE), not null
#  discarded_at                                :datetime
#  family_redirection_unique_visit_rate        :float
#  family_redirection_url_unique_visits_count  :integer
#  family_redirection_url_visits_count         :integer
#  family_redirection_urls_count               :integer
#  family_redirection_visit_rate               :float
#  first_name                                  :string           not null
#  gender                                      :string
#  group_end                                   :date
#  group_start                                 :date
#  group_status                                :string           default("waiting")
#  last_name                                   :string           not null
#  pmi_detail                                  :string
#  registration_source                         :string
#  registration_source_details                 :string
#  security_code                               :string
#  security_token                              :string
#  should_contact_parent1                      :boolean          default(FALSE), not null
#  should_contact_parent2                      :boolean          default(FALSE), not null
#  src_url                                     :string
#  created_at                                  :datetime         not null
#  updated_at                                  :datetime         not null
#  child_support_id                            :bigint
#  group_id                                    :bigint
#  parent1_id                                  :bigint           not null
#  parent2_id                                  :bigint
#
# Indexes
#
#  index_children_on_birthdate         (birthdate)
#  index_children_on_child_support_id  (child_support_id)
#  index_children_on_discarded_at      (discarded_at)
#  index_children_on_gender            (gender)
#  index_children_on_group_id          (group_id)
#  index_children_on_parent1_id        (parent1_id)
#  index_children_on_parent2_id        (parent2_id)
#
# Foreign Keys
#
#  fk_rails_...  (parent1_id => parents.id)
#  fk_rails_...  (parent2_id => parents.id)
#

require "rails_helper"

RSpec.describe Child, type: :model do
  let_it_be(:first_group, reload: true) { FactoryBot.create(:group, expected_children_number: 1) }
  let_it_be(:second_group, reload: true) { FactoryBot.create(:group, expected_children_number: 2) }

  let_it_be(:first_parent, reload: true) { FactoryBot.create(:parent, postal_code: 75_018) }
  let_it_be(:second_parent, reload: true) { FactoryBot.create(:parent, postal_code: 75_020) }
  let_it_be(:third_parent, reload: true) { FactoryBot.create(:parent, postal_code: 45_380) }
  let_it_be(:fourth_parent, reload: true) { FactoryBot.create(:parent, postal_code: 93_600) }
  let_it_be(:fifth_parent, reload: true) { FactoryBot.create(:parent, postal_code: 45_290) }

  let!(:first_child) { FactoryBot.create(:child, parent1: first_parent, parent2: second_parent, birthdate: Time.zone.today.prev_month, group: first_group, group_status: 'active') }
  let!(:second_child) { FactoryBot.create(:child, parent1: third_parent, parent2: second_parent, birthdate: Time.zone.today.prev_month(8), group: second_group, group_status: 'paused') }
  let!(:third_child) { FactoryBot.create(:child, parent1: first_parent, parent2: second_parent, birthdate: Time.zone.today.prev_month(14), group: second_group, group_status: 'active') }
  let!(:fourth_child) { FactoryBot.create(:child, parent1: first_parent, parent2: third_parent, birthdate: Time.zone.today.prev_day(3)) }
  let!(:fifth_child) { FactoryBot.create(:child, parent1: fourth_parent, parent2: fifth_parent, birthdate: Time.zone.today.prev_month(27)) }

  describe "Validations" do
    context "succeed" do
      it "if minimal attributes are present" do
        expect(first_child).to be_valid
      end

      it "if the child's gender is provided by Child::GENDERS" do
        first_child.update! gender: Child::GENDERS.sample
        expect(first_child).to be_valid
      end
    end

    context "names formatting" do
      it "capitalizes the first name and upcases the last name on save" do
        first_child.update! first_name: "  jean-pierre ", last_name: " éloïse dupont "

        expect(first_child.first_name).to eq "Jean-Pierre"
        expect(first_child.last_name).to eq "ÉLOÏSE DUPONT"
      end
    end

    context "fail" do
      let(:new_child) { FactoryBot.build(:child, first_name: first_child.first_name, birthdate: first_child.birthdate, parent1: first_child.parent1) }

      it "if the child's gender isn't provided by Child::GENDERS" do
        first_child.gender = 'X'
        expect(first_child).not_to be_valid
      end

      it "if the child doesn't have first name" do
        first_child.first_name = nil
        expect(first_child).not_to be_valid
      end

      it "if the child doesn't have last name" do
        first_child.last_name = nil
        expect(first_child).not_to be_valid
      end

      it "if the child doesn't have birthdate" do
        first_child.birthdate = nil
        expect(first_child).not_to be_valid
      end

      it "if the child doesn't have security code" do
        first_child.security_code = nil
        expect(first_child).not_to be_valid
      end

      it "if the child exists yet" do
        expect(new_child.save).to be true
      end
    end
  end

  describe "#min_birthdate" do
    context "returns" do
      it "the date 30 months ago" do
        expect(Child.min_birthdate).to eq Time.zone.today - 30.months
      end
    end
  end

  describe "#max_birthdate" do
    context "returns" do
      it "today date" do
        expect(Child.max_birthdate).to eq Time.zone.today
      end
    end
  end

  describe ".months" do
    context "returns" do
      it "a number of months old" do
        expect(first_child.months).to eq 1
      end
    end
  end

  describe ".strict_siblings" do
    context "returns" do
      it "the child strict siblings" do
        expect(first_child.strict_siblings).to match_array [third_child]
      end
    end
  end

  describe ".true_siblings" do
    context "returns" do
      it "the child siblings" do
        expect(first_child.true_siblings).to match_array [second_child, third_child, fourth_child]
      end
    end
  end

  # describe ".main_sibling" do
  #   context "returns" do
  #     let!(:sixth_child) { FactoryBot.create(:child, parent1: fourth_parent, parent2: fifth_parent, birthdate: Time.zone.today.prev_month) }
  #     let!(:seventh_child) { FactoryBot.create(:child, birthdate: Time.zone.today.prev_month(2)) }
  #     let!(:eighth_child) { FactoryBot.create(:child, parent1: seventh_child.parent1 , parent2: seventh_child.parent2, birthdate: Time.zone.today.prev_month) }

  #     it "the current_child child_support if it exists" do
  #       expect(sixth_child.main_sibling).to eq fifth_child
  #       expect(seventh_child.child_support_id).to eq eighth_child.child_support_id
  #       expect(seventh_child.main_sibling).to be_nil
  #     end
  #   end
  # end

  describe ".create_support!" do
    context "create" do
      it "child_support for the child and all their siblings" do
        first_child.create_support!
        expect(first_child.child_support).not_to be_nil
        first_child.true_siblings.each do |sibling|
          expect(sibling.child_support).to eq first_child.child_support
        end
      end
    end
  end

  # describe ".add_to_group" do
    # context "if the child has less than 4 months add to" do
    #   let(:date) { Time.zone.today.prev_day }
    #   let!(:third_group) { FactoryBot.create(:group, expected_children_number: 1, started_at: date.next_occurring(:monday)) }
    #   let!(:sixth_child) { FactoryBot.create(:child, birthdate: date.prev_month(4)) }
    #   let!(:seventh_child) { FactoryBot.create(:child, birthdate: date) }

    #   it "next available group in 4 months after its birthdate" do
    #     sixth_child.add_to_group
    #     expect(sixth_child.group_id).to eq third_group.id
    #   end

    #   it "no group if none will be available in 4 months after the its birthdate" do
    #     seventh_child.add_to_group
    #     expect(seventh_child.group_id).to be_nil
    #   end
    # end

    # context "if the child has not siblings" do
    #   let!(:eighth_child) { FactoryBot.create(:child, birthdate: Time.zone.today.prev_month(8)) }
    #   let!(:fourth_group) { FactoryBot.create(:group)}

    #   it "add it to the next available group" do
    #     eighth_child.add_to_group
    #     expect(eighth_child.group_id).to eq fourth_group.id
    #   end
    # end

    # context "if the main sibling has more than 36 months" do
    #   let!(:fifth_group) { FactoryBot.create(:group, expected_children_number: 1, started_at: Time.zone.today.next_occurring(:monday)) }
    #   let!(:ninth_child) { FactoryBot.create(:child) }
    #   let!(:tenth_child) { FactoryBot.create(:child, parent1: ninth_child.parent1, birthdate: Time.zone.today.prev_month(8)) }
    #   let!(:eleventh_child) { FactoryBot.create(:child, parent1: ninth_child.parent1, birthdate: Time.zone.today.prev_month(9)) }

    #   it "and if there are next available group, add the child to it or leave the child on waiting" do
    #     ninth_child.update(birthdate: ninth_child.birthdate.prev_month(50))
    #     tenth_child.add_to_group
    #     expect(tenth_child.group_id).to eq fifth_group.id
    #   end

      # it "and if there is no next available group, leave the child on waiting" do
        # ninth_child.update(birthdate: ninth_child.birthdate.prev_month(50))
        # eleventh_child.add_to_group
        # expect(eleventh_child.group_id).to be_nil
    #   end
    # end

    # context "if the are main sibling group" do
    #   it "is started, leave the child on waiting" do
    #   end

    #   it "is not started, add the child to it" do
    #   end
    # end
  # end

  describe "#months_gteq" do
    context "returns" do
      it "children with a birthdate at the most equal to x months ago" do
        expect(Child.months_gteq(25)).to match_array [fifth_child]
      end
    end
  end

  describe "#months_lt" do
    context "returns" do
      it "children with a birthdate strictly greater than x months ago" do
        expect(Child.months_lt(1)).to match_array [fourth_child]
      end
    end
  end

  describe "#months_equals" do
    context "returns" do
      it "children with a birthdate equals to x months ago" do
        expect(Child.months_equals(1)).to eq [first_child]
        expect(Child.months_equals(8)).to eq [second_child]
        expect(Child.months_equals(14)).to eq [third_child]
        expect(Child.months_equals(27)).to eq [fifth_child]
      end
    end
  end

  describe "#months_between" do
    context "returns" do
      it "children with a birthdate between x and y months ago" do
        expect(Child.months_between(2, 15)).to match_array [second_child, third_child]
      end
    end
  end

  describe "#months_between_0_and_12" do
    context "returns" do
      it "children with a birthdate between 0 and 12 months ago" do
        expect(Child.months_between_0_and_12).to match_array [first_child, second_child, fourth_child]
      end
    end
  end

  describe "#months_between_12_and_24" do
    context "returns" do
      it "children with a birthdate between 12 and 24 months ago" do
        expect(Child.months_between_12_and_24).to match_array [third_child]
      end
    end
  end

  describe "#months_more_than_24" do
    context "returns" do
      it "children with a birthdate more than 24 months ago" do
        expect(Child.months_more_than_24).to match_array [fifth_child]
      end
    end
  end

  describe "#with_support" do
    context "returns" do
      before do
        second_child.update_column(:child_support_id, :nil)
        third_child.update_column(:child_support_id, :nil)
      end

      it "children with child_support" do
        expect(Child.with_support).to match_array [first_child, fourth_child, fifth_child]
      end
    end
  end

  describe "#without_support" do
    context "returns" do
      before do
        second_child.update_column(:child_support_id, :nil)
        third_child.update_column(:child_support_id, :nil)
      end

      it "children without child_support" do
        expect(Child.without_support).to match_array [second_child, third_child]
      end
    end
  end

  describe "#postal_code_contains" do
    context "returns" do
      it "children with first parent's postal code contains the parameter" do
        expect(Child.postal_code_contains(501)).to match_array [first_child, third_child, fourth_child]
      end
    end
  end

  describe "#postal_code_ends_with" do
    context "returns" do
      it "children with first parent's postal code ends with the parameter" do
        expect(Child.postal_code_ends_with(600)).to match_array [fifth_child]
      end
    end
  end

  describe "#postal_code_equals" do
    context "returns" do
      it "children with first parent's postal code is the parameter" do
        expect(Child.postal_code_equals(45380)).to match_array [second_child]
      end
    end
  end

  describe "#postal_code_starts_with" do
    context "returns" do
      it "children with first parent's postal code starts with the parameter" do
        expect(Child.postal_code_contains(75)).to match_array [first_child, third_child, fourth_child]
      end
    end
  end

  describe "#with_group" do
    context "returns" do
      it "children with group" do
        first_child.update_column(:group_id, first_group.id)
        second_child.update_column(:group_id, first_group.id)
        third_child.update_column(:group_id, first_group.id)
        fourth_child.update_column(:group_id, first_group.id)
        fifth_child.update_column(:group_id, :nil)
        expect(Child.with_group).to match_array [first_child, second_child, third_child, fourth_child]
      end
    end
  end

  describe "#without_group" do
    context "returns" do
      it "children without group" do
        first_child.update_column(:group_id, first_group.id)
        second_child.update_column(:group_id, first_group.id)
        third_child.update_column(:group_id, first_group.id)
        fourth_child.update_column(:group_id, first_group.id)
        fifth_child.update_column(:group_id, :nil)
        expect(Child.without_group).to match_array [fifth_child]
      end
    end
  end

  describe "#active_group_id_in" do
    context "returns" do
      it "children in the group in parameter and doesn't have quit" do
        expect(Child.active_group_id_in(second_group.id)).to match_array [third_child]
      end
    end
  end

  describe '#utm_source' do
    it 'lit la valeur du tag utm_source' do
      expect(Child.new(tag_list: ['utm_source=chatgpt.com']).utm_source).to eq 'chatgpt.com'
    end

    it 'se rabat sur src_url à défaut de tag' do
      expect(Child.new(src_url: 'https://1001mots.org/inscription?utm_source=caf01').utm_source).to eq 'caf01'
    end

    it "vaut nil quand aucune source n'est trouvée" do
      expect(Child.new.utm_source).to be_nil
    end
  end

  describe '#ai_sourced_registration?' do
    def ai_sourced?(tag_list: [], src_url: nil)
      Child.new(tag_list: tag_list, src_url: src_url).ai_sourced_registration?
    end

    context 'à partir du tag utm_source' do
      it 'détecte chatgpt.com' do
        expect(ai_sourced?(tag_list: ['utm_source=chatgpt.com'])).to be true
      end

      it 'détecte claude.ai' do
        expect(ai_sourced?(tag_list: ['utm_source=claude.ai'])).to be true
      end

      it 'détecte gemini.google.com' do
        expect(ai_sourced?(tag_list: ['utm_source=gemini.google.com'])).to be true
      end

      it 'ignore la casse' do
        expect(ai_sourced?(tag_list: ['utm_source=ChatGPT.com'])).to be true
      end

      it 'reconnaît le mot-clé nu, sans domaine' do
        expect(ai_sourced?(tag_list: ['utm_source=chatgpt'])).to be true
      end

      it 'ne se déclenche pas sur une source légitime' do
        expect(ai_sourced?(tag_list: ['utm_source=caf01'])).to be false
      end

      it 'ignore les autres tags utm' do
        expect(ai_sourced?(tag_list: ['utm_medium=chatgpt', 'utm_source=caf01'])).to be false
      end

      it 'retient le tag utm_source parmi plusieurs tags' do
        expect(ai_sourced?(tag_list: ['inscription3', 'utm_medium=mail', 'utm_source=chatgpt.com'])).to be true
      end
    end

    context 'repli sur src_url quand le tag est absent' do
      it "détecte le paramètre utm_source de l'URL" do
        expect(ai_sourced?(src_url: 'https://1001mots.org/inscription?utm_source=chatgpt.com&utm_medium=referral')).to be true
      end

      it "ne se déclenche pas sur une source légitime dans l'URL" do
        expect(ai_sourced?(src_url: 'https://1001mots.org/inscription?utm_source=caf01')).to be false
      end

      it 'renvoie false pour une URL sans utm_source' do
        expect(ai_sourced?(src_url: 'https://1001mots.org/inscription')).to be false
      end

      it 'renvoie false sans lever pour une URL malformée' do
        expect(ai_sourced?(src_url: 'pas une url du tout ::')).to be false
      end
    end

    context 'priorité et cas limites' do
      it 'privilégie le tag sur src_url' do
        expect(ai_sourced?(tag_list: ['utm_source=caf01'], src_url: 'https://1001mots.org/inscription?utm_source=chatgpt.com')).to be false
      end

      it 'renvoie false sans tag ni src_url' do
        expect(ai_sourced?).to be false
      end

      it 'renvoie false pour un tag utm_source vide' do
        expect(ai_sourced?(tag_list: ['utm_source='])).to be false
      end
    end
  end

  describe ".ok_for_solicitation_is" do
    let!(:enfant_oui) { FactoryBot.create(:child).tap { |child| child.child_support.update!(ok_for_solicitation: true) } }
    let!(:enfant_non) { FactoryBot.create(:child).tap { |child| child.child_support.update!(ok_for_solicitation: false) } }
    let!(:enfant_vide) { FactoryBot.create(:child) }

    it "retourne les enfants dont la fiche est à Oui" do
      expect(Child.ok_for_solicitation_is("yes")).to contain_exactly(enfant_oui)
    end

    it "retourne les enfants dont la fiche est à Non" do
      expect(Child.ok_for_solicitation_is("no")).to contain_exactly(enfant_non)
    end

    it "retourne les enfants dont la fiche est vide" do
      resultat = Child.ok_for_solicitation_is("empty")

      expect(resultat).to include(enfant_vide)
      expect(resultat).not_to include(enfant_oui, enfant_non)
    end

    it "ne retourne aucun enfant pour une valeur inconnue" do
      expect(Child.ok_for_solicitation_is("peut-être")).to be_empty
    end
  end

  describe 'changement manuel du parent 1 d\'un enfant de cohorte attribuée' do
    it "rattache l'enfant à la fiche de sa fratrie et archive son ancienne fiche" do
      supporter = FactoryBot.create(:admin_user, user_role: 'caller')
      group = FactoryBot.create(:group, supporters_assigned_at: Time.zone.now)
      child = FactoryBot.create(:child, first_name: 'Hugo', last_name: 'Petit')
      child.update!(group: group, group_status: 'active')
      child.child_support.update!(supporter: supporter)
      sibling = FactoryBot.create(:child, first_name: 'Lou', last_name: 'Petit')
      sibling.child_support.update!(supporter: supporter)
      old_child_support = child.child_support

      child.update!(parent1: sibling.parent1)

      expect(child.reload).to have_attributes(parent1_id: sibling.parent1_id, child_support_id: sibling.child_support_id)
      expect(old_child_support.reload).to be_discarded
    end
  end

  describe 'case « contacter parent 2 » quand les deux parents ont le même numéro' do
    context 'quand les deux numéros sont saisis dans des formats différents' do
      it "décoche la case à l'enregistrement" do
        parent1 = FactoryBot.build(:parent, phone_number: '06 12 34 56 78')
        parent2 = FactoryBot.build(:parent, phone_number: '+33 6 12 34 56 78')
        child = FactoryBot.build(:child, parent1: parent1, parent2: parent2, should_contact_parent2: true)

        child.save!

        expect(child.reload.should_contact_parent2).to be false
      end
    end

    context "quand les deux numéros diffèrent d'un chiffre" do
      it 'laisse la case cochée' do
        parent1 = FactoryBot.build(:parent, phone_number: '06 12 34 56 78')
        parent2 = FactoryBot.build(:parent, phone_number: '06 12 34 56 79')
        child = FactoryBot.build(:child, parent1: parent1, parent2: parent2, should_contact_parent2: true)

        child.save!

        expect(child.reload.should_contact_parent2).to be true
      end
    end

    context 'quand la case est recochée à la main' do
      it "enregistre l'enfant sans erreur et décoche la case" do
        parent1 = FactoryBot.create(:parent, phone_number: '0612345678')
        parent2 = FactoryBot.create(:parent, phone_number: '0612345678')
        child = FactoryBot.create(:child, parent1: parent1, parent2: parent2)

        saved = child.update(should_contact_parent2: true)

        expect(saved).to be true
        expect(child.errors).to be_empty
        expect(child.reload.should_contact_parent2).to be false
      end
    end

    context "quand le parent 1 n'est pas contacté" do
      it 'décoche la case du parent 2 sans toucher à celle du parent 1 ni au statut' do
        parent1 = FactoryBot.create(:parent, phone_number: '0612345678')
        parent2 = FactoryBot.create(:parent, phone_number: '0612345678')
        child = FactoryBot.create(:child, parent1: parent1, parent2: parent2, should_contact_parent1: false, group_status: 'waiting')
        child.update_column(:should_contact_parent2, true)

        child.update!(first_name: 'Léana')

        expect(child.reload).to have_attributes(should_contact_parent1: false, should_contact_parent2: false, group_status: 'waiting')
      end
    end
  end
end
