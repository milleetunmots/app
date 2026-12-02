require "rails_helper"

RSpec.describe "Formulaire d'inscription", type: :system do
  before { driven_by :rack_test }

  context "sur le formulaire PMI" do
    it "affiche le formulaire et le bouton Valider" do
      visit "/inscription3"

      expect(page).to have_css("form#new_child")
      expect(page).to have_button("Valider")
    end
  end

  describe "date de naissance" do
    ["/inscription3", "/inscriptioncaf"].each do |path|
      it "est vide à l'ouverture de #{path}" do
        travel_to Date.new(2026, 11, 12)

        visit path

        expect(find("#child_birthdate_3i").value).to eq("")
        expect(find("#child_birthdate_2i").value).to eq("")
        expect(find("#child_birthdate_1i").value).to eq("")
      end
    end

    it "propose les années des 30 derniers mois pour le premier et le deuxième enfant" do
      travel_to Date.new(2026, 12, 2)

      visit "/inscriptionmsa"

      ["#child_birthdate_1i", "#child_siblings_0_birthdate_1i"].each do |select|
        years = find(select, visible: :all).all("option", visible: :all).map(&:value).reject(&:empty?)
        expect(years).to eq(%w[2024 2025 2026])
      end
    end

    it "commence chaque liste par un libellé d'attente sans valeur" do
      visit "/inscriptioncaf"

      { "#child_birthdate_3i" => "Jour", "#child_birthdate_2i" => "Mois", "#child_birthdate_1i" => "Année" }.each do |select, label|
        first_option = find(select).first("option")
        expect([first_option.text, first_option.value]).to eq([label, ""])
      end
    end
  end
end
