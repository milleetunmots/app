require 'rails_helper'

RSpec.describe ChildSupport::VerifyAvailableModulesTaskService do
  describe '#call' do
    let(:started_at) { Date.new(2026, 1, 5) }
    let(:verification_date) { Date.new(2026, 2, 19) }
    let(:select_module_date) { Date.new(2026, 3, 20) }

    def create_child_without_available_modules(group:, birthdate:)
      FactoryBot.create(:child, group: group, group_status: 'active').tap do |child|
        child.update_column(:birthdate, birthdate)
        child.create_support!
      end
    end

    context "quand l'enfant aura 35 mois au prochain choix de module" do
      it "ne crée pas de tâche pour la cohorte" do
        travel_to verification_date
        FactoryBot.create(:admin_user, email: ENV['OPERATION_PROJECT_MANAGER_EMAIL'])
        group = FactoryBot.create(:group, started_at: started_at).tap { |created| created.update_column(:support_modules_count, 4) }
        create_child_without_available_modules(group: group, birthdate: select_module_date - 35.months)

        described_class.new(group.id).call

        expect(Task.where("title LIKE 'Il manque des choix%'")).to be_empty
      end
    end

    context "quand l'enfant aura moins de 35 mois au prochain choix de module" do
      it "crée une tâche listant l'enfant" do
        travel_to verification_date
        FactoryBot.create(:admin_user, email: ENV['OPERATION_PROJECT_MANAGER_EMAIL'])
        group = FactoryBot.create(:group, started_at: started_at).tap { |created| created.update_column(:support_modules_count, 4) }
        child = create_child_without_available_modules(group: group, birthdate: select_module_date - 35.months + 1.day)

        described_class.new(group.id).call

        task = Task.find_by!(title: "Il manque des choix à préparer pour la cohorte \"#{group.name}\"")
        expect(task.description).to include(child.decorate.name)
      end
    end
  end
end
