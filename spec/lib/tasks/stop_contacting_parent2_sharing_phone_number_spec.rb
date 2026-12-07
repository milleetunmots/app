require 'rails_helper'
require 'rake'

RSpec.describe 'child:*_parent2_sharing_parent1_phone_number' do
  before(:all) do
    Rake.application.rake_require('tasks/stop_contacting_parent2_sharing_phone_number', [Rails.root.join('lib').to_s])
    Rake::Task.define_task(:environment)
  end

  def create_child(parent1_phone_number:, parent2_phone_number:, should_contact_parent2:, **attributes)
    parent1 = FactoryBot.create(:parent, phone_number: parent1_phone_number)
    parent2 = FactoryBot.create(:parent, phone_number: parent2_phone_number)
    child = FactoryBot.create(:child, parent1: parent1, parent2: parent2, **attributes)
    child.update_column(:should_contact_parent2, should_contact_parent2)
    child
  end

  def create_children
    {
      lea: create_child(parent1_phone_number: '0612345678', parent2_phone_number: '0612345678', should_contact_parent2: true, group: FactoryBot.create(:group, started_at: 2.weeks.ago.prev_occurring(:monday)), group_status: 'active'),
      tom: create_child(parent1_phone_number: '0622222222', parent2_phone_number: '0622222222', should_contact_parent2: true, discarded_at: 1.day.ago),
      noe: create_child(parent1_phone_number: '0633333333', parent2_phone_number: '0644444444', should_contact_parent2: true),
      zoe: create_child(parent1_phone_number: '0655555555', parent2_phone_number: '0655555555', should_contact_parent2: false)
    }
  end

  describe 'child:list_parent2_sharing_parent1_phone_number' do
    let(:task) { Rake::Task['child:list_parent2_sharing_parent1_phone_number'] }

    before { task.reenable }

    it 'liste les enfants concernés, archivés compris, sans rien modifier' do
      children = create_children

      expect { task.invoke }.to output(/Enfant ##{children[:lea].id}\n.*Enfant ##{children[:tom].id}\n2 enfant\(s\) concerné\(s\)/m).to_stdout

      expect(children.values.map { |child| child.reload.should_contact_parent2 }).to eq([true, true, true, false])
    end

    it "n'affiche ni les enfants aux numéros différents ni ceux dont la case est décochée" do
      children = create_children

      expect { task.invoke }.not_to output(/Enfant ##{children[:noe].id}\n|Enfant ##{children[:zoe].id}\n/).to_stdout
    end
  end

  describe 'child:fix_parent2_sharing_parent1_phone_number' do
    let(:task) { Rake::Task['child:fix_parent2_sharing_parent1_phone_number'] }

    before { task.reenable }

    context 'hors production' do
      it "refuse de s'exécuter et ne modifie aucune case" do
        child = create_child(parent1_phone_number: '0612345678', parent2_phone_number: '0612345678', should_contact_parent2: true)

        expect { task.invoke }.to raise_error(SystemExit).and output(/production/).to_stderr

        expect(child.reload.should_contact_parent2).to be true
      end
    end

    context 'en production' do
      before { allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new('production')) }

      it 'décoche la case des enfants concernés, archivés compris, et seulement eux' do
        children = create_children

        expect { task.invoke }.to output(/2 enfant\(s\) corrigé\(s\)/).to_stdout

        expect(children.values.map { |child| child.reload.should_contact_parent2 }).to eq([false, false, true, false])
      end

      it 'ne modifie plus rien quand on la relance' do
        children = create_children
        task.invoke
        task.reenable
        updated_at_before = children.values.map { |child| child.reload.updated_at }

        expect { task.invoke }.to output("0 enfant(s) corrigé(s)\n").to_stdout

        expect(children.values.map { |child| child.reload.should_contact_parent2 }).to eq([false, false, true, false])
        expect(children.values.map(&:updated_at)).to eq(updated_at_before)
      end
    end
  end
end
