# One-shot, exécutée en production le 08/12/2026
#   rake child:list_parent2_sharing_parent1_phone_number
#   rake child:fix_parent2_sharing_parent1_phone_number
namespace :child do
  concerned_children = -> {
    Child.where(should_contact_parent2: true).where.not(parent2_id: nil).includes(:parent1, :parent2)
         .find_each.select(&:parents_share_phone_number?)
  }

  desc 'Liste les enfants dont le parent 2, au numéro du parent 1, est encore à contacter'
  task list_parent2_sharing_parent1_phone_number: :environment do
    children = concerned_children.call
    children.each { |child| puts "Enfant ##{child.id}" }
    puts "#{children.size} enfant(s) concerné(s)"
  end

  desc 'Décoche « contacter parent 2 » quand le parent 2 a le numéro du parent 1'
  task fix_parent2_sharing_parent1_phone_number: :environment do
    abort 'ERREUR : tâche réservée à la production' unless Rails.env.production?

    children = concerned_children.call
    children.each do |child|
      child.stop_contacting_parent2_sharing_parent1_phone_number!
      puts "Enfant ##{child.id} corrigé"
    end
    puts "#{children.size} enfant(s) corrigé(s)"
  end
end
