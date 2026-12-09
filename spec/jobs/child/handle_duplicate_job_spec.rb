require 'rails_helper'

RSpec.describe Child::HandleDuplicateJob do
  before do
    stub_request(:post, 'https://api.aircall.io/v1/contacts')
      .to_return(status: 200, body: '{"contact": {"id": 123}}', headers: {})
  end

  def create_child_with_both_parents(created_at:, first_name:, last_name:, birthdate:, phones:)
    travel_to(created_at) do
      parent1 = FactoryBot.create(:parent, phone_number: phones.first)
      parent2 = FactoryBot.create(:parent, phone_number: phones.second)
      FactoryBot.create(:child, first_name: first_name, last_name: last_name, birthdate: birthdate, parent1: parent1, parent2: parent2)
    end
  end

  describe '#perform' do
    context 'quand une famille réinscrit son enfant dans une cohorte non attribuée' do
      it 'garde la première inscription et archive la réinscription au passage du lendemain matin' do
        identity = { first_name: 'Léa', last_name: 'Martin', birthdate: Date.new(2026, 10, 10), phones: %w[0755840000 0755840001] }
        child = create_child_with_both_parents(created_at: Time.zone.local(2027, 1, 4, 10), **identity)
        duplicate = create_child_with_both_parents(created_at: Time.zone.local(2027, 1, 12, 18), **identity)
        group = FactoryBot.create(:group, name: 'mars27-A', started_at: Date.new(2027, 3, 1))
        [child, duplicate].each { |registered_child| registered_child.update!(group: group, group_status: 'active') }

        travel_to(Time.zone.local(2027, 1, 13, 6)) { Child::HandleDuplicateJob.perform_now }

        expect(child.reload).not_to be_discarded
        expect(child).to have_attributes(group_id: group.id, group_status: 'active')
        expect(duplicate.reload).to be_discarded
        expect(Child.kept.potential_duplicates).not_to include(child)
      end
    end

    context "quand la cohorte de l'enfant réinscrit est attribuée avant le passage" do
      it 'ne modifie aucune des deux inscriptions, qui restent dans les doublons potentiels' do
        identity = { first_name: 'Hugo', last_name: 'Petit', birthdate: Date.new(2026, 9, 5), phones: %w[0755850000 0755850001] }
        child = create_child_with_both_parents(created_at: Time.zone.local(2027, 1, 5, 10), **identity)
        duplicate = create_child_with_both_parents(created_at: Time.zone.local(2027, 1, 12, 8), **identity)
        group = FactoryBot.create(:group, name: 'mars27-B', started_at: Date.new(2027, 3, 1))
        [child, duplicate].each { |registered_child| registered_child.update!(group: group, group_status: 'active') }
        group.update!(supporters_assigned_at: Time.zone.local(2027, 1, 12, 10))

        travel_to(Time.zone.local(2027, 1, 13, 6)) { Child::HandleDuplicateJob.perform_now }

        [child, duplicate].each do |registered_child|
          expect(registered_child.reload).not_to be_discarded
          expect(registered_child).to have_attributes(group_id: group.id, group_status: 'active')
        end
        expect(Child.kept.potential_duplicates).to include(child, duplicate)
      end
    end

    context "quand un enfant en attente partage le téléphone du parent d'un enfant d'une cohorte non attribuée" do
      it 'le rattache à la fiche de sa fratrie et le fait entrer dans sa cohorte le jour même' do
        sibling = travel_to(Time.zone.local(2027, 1, 2, 10)) do
          FactoryBot.create(:child, first_name: 'Nina', last_name: 'Roux', birthdate: Date.new(2026, 6, 1), parent1: FactoryBot.create(:parent, phone_number: '0755860000'))
        end
        waiting_child = travel_to(Time.zone.local(2027, 1, 5, 10)) do
          FactoryBot.create(:child, first_name: 'Malo', last_name: 'Roux', birthdate: Date.new(2026, 9, 1), parent1: FactoryBot.create(:parent, phone_number: '0755860000'))
        end
        group = FactoryBot.create(:group, name: 'mars27-C', started_at: Date.new(2027, 3, 1))
        sibling.update!(group: group, group_status: 'active')
        waiting_child.update!(group: nil, group_status: 'waiting')

        travel_to(Time.zone.local(2027, 1, 12, 6)) { Child::HandleDuplicateJob.perform_now }

        expect(waiting_child.reload).to have_attributes(child_support_id: sibling.child_support_id, group_id: group.id, group_status: 'active')
      end
    end

    context "quand une fiche d'une cohorte avec appels démarrée reste sans accompagnante" do
      it 'crée une tâche à chaque passage' do
        operation_manager = FactoryBot.create(:admin_user, email: 'operation_manager@example.com')
        stub_const('ENV', ENV.to_h.merge('OPERATION_PROJECT_MANAGER_EMAIL' => operation_manager.email))
        child = travel_to(Time.zone.local(2027, 1, 10, 10)) { FactoryBot.create(:child, birthdate: Date.new(2026, 6, 1)) }
        group = FactoryBot.create(:group, name: 'janv27-A', type_of_support: 'with_calls', started_at: Date.new(2027, 1, 4), is_programmed: true, support_module_programmed: 1)
        child.update!(group: group, group_status: 'active')

        [11, 12, 13, 14].each { |day| travel_to(Time.zone.local(2027, 1, day, 6)) { Child::HandleDuplicateJob.perform_now } }

        tasks = Task.where(title: "Des fiches de suivi n'ont pas d'accompagnante")
        expect(tasks.count).to eq(4)
        expect(tasks.map(&:assignee_id).uniq).to eq([operation_manager.id])
        expect(tasks).to all(have_attributes(description: include("/admin/child_supports/#{child.child_support_id}/edit")))
      end
    end

    context "quand une fiche d'une cohorte sans appels démarrée n'a pas d'accompagnante" do
      it 'ne crée pas de tâche' do
        operation_manager = FactoryBot.create(:admin_user, email: 'operation_manager@example.com')
        stub_const('ENV', ENV.to_h.merge('OPERATION_PROJECT_MANAGER_EMAIL' => operation_manager.email))
        child = travel_to(Time.zone.local(2027, 1, 10, 10)) { FactoryBot.create(:child, birthdate: Date.new(2026, 6, 1)) }
        group = FactoryBot.create(:group, name: 'janv27-B', type_of_support: 'without_calls', started_at: Date.new(2027, 1, 4), is_programmed: true, support_module_programmed: 1)
        child.update!(group: group, group_status: 'active')

        travel_to(Time.zone.local(2027, 1, 13, 6)) { Child::HandleDuplicateJob.perform_now }

        expect(child.child_support.reload.supporter_id).to be_nil
        expect(Task.count).to eq(0)
      end
    end

    context "quand il n'y a ni doublon ni fiche sans accompagnante" do
      it "n'archive rien et ne crée pas de tâche" do
        operation_manager = FactoryBot.create(:admin_user, email: 'operation_manager@example.com')
        stub_const('ENV', ENV.to_h.merge('OPERATION_PROJECT_MANAGER_EMAIL' => operation_manager.email))
        child = travel_to(Time.zone.local(2027, 1, 10, 10)) { FactoryBot.create(:child, birthdate: Date.new(2026, 6, 1)) }
        group = FactoryBot.create(:group, name: 'janv27-C', type_of_support: 'with_calls', started_at: Date.new(2027, 1, 4), is_programmed: true, support_module_programmed: 1)
        child.update!(group: group, group_status: 'active')
        child.child_support.update!(supporter: operation_manager)

        travel_to(Time.zone.local(2027, 1, 13, 6)) { Child::HandleDuplicateJob.perform_now }

        expect(Child.discarded.count).to eq(0)
        expect(Parent.discarded.count).to eq(0)
        expect(ChildSupport.discarded.count).to eq(0)
        expect(Task.count).to eq(0)
      end
    end
  end
end
