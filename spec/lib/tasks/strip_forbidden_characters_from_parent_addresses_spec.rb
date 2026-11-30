require 'rails_helper'
require 'rake'

RSpec.describe 'parents:*_forbidden_address_characters' do
  before(:all) do
    Rake.application.rake_require('tasks/strip_forbidden_characters_from_parent_addresses', [Rails.root.join('lib').to_s])
    Rake::Task.define_task(:environment)
  end

  describe 'parents:list_forbidden_address_characters' do
    let(:task) { Rake::Task['parents:list_forbidden_address_characters'] }

    before { task.reenable }

    it 'liste les parents concernés avec la correction prévue, sans rien modifier' do
      parent = FactoryBot.create(:parent)
      parent.update_column(:address, '12 rue_des Lilas')

      expect { task.invoke }.to output(/1 parent\(s\) concerné\(s\).*Parent ##{parent.id}.*"12 rue_des Lilas" -> "12 rue des Lilas"/m).to_stdout

      expect(parent.reload.address).to eq('12 rue_des Lilas')
    end

    it "n'affiche pas les parents dont l'adresse est valide" do
      parent = FactoryBot.create(:parent)

      expect { task.invoke }.not_to output(/Parent ##{parent.id}/).to_stdout
    end
  end

  describe 'parents:strip_forbidden_address_characters' do
    let(:task) { Rake::Task['parents:strip_forbidden_address_characters'] }

    before { task.reenable }

    context 'hors production' do
      it "refuse de s'exécuter et ne modifie aucune adresse" do
        parent = FactoryBot.create(:parent)
        parent.update_column(:address, '12 rue_des Lilas')

        expect { task.invoke }.to raise_error(SystemExit).and output(/production/).to_stderr

        expect(parent.reload.address).to eq('12 rue_des Lilas')
      end
    end

    context 'en production' do
      before { allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new('production')) }

      it "retire les caractères interdits de l'adresse et du nom sur la boîte aux lettres" do
        parent = FactoryBot.create(:parent)
        parent.update_columns(address: '12 rue_des Lilas #3', letterbox_name: 'Famille=Martin')

        expect { task.invoke }.to output(/Parent ##{parent.id} corrigé/).to_stdout

        parent.reload
        expect(parent.address).to eq('12 rue des Lilas 3')
        expect(parent.letterbox_name).to eq('Famille Martin')
        expect(parent).to be_valid
      end

      it 'reporte la nouvelle adresse sur le co-parent' do
        parent1 = FactoryBot.create(:parent)
        parent2 = FactoryBot.create(:parent)
        FactoryBot.create(:child, parent1: parent1, parent2: parent2)
        parent1.update_column(:address, '12 rue_des Lilas')

        expect { task.invoke }.to output.to_stdout

        expect(parent2.reload.address).to eq('12 rue des Lilas')
      end

      it 'ne touche pas aux adresses valides' do
        parent = FactoryBot.create(:parent)

        expect { task.invoke }.to output(/0 parent\(s\) concerné\(s\)/).to_stdout

        expect(parent.reload.updated_at).to eq(parent.updated_at)
      end
    end
  end
end
