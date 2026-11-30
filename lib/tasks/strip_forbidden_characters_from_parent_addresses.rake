# One-shot, exécutée en production le JJ/MM/AAAA
#   rake parents:list_forbidden_address_characters
#   rake parents:strip_forbidden_address_characters
namespace :parents do
  clean = ->(text) { text&.gsub(ApplicationRecord::REGEX_FORBIDDEN_ADDRESS_CHARACTERS, ' ')&.squish }
  concerned_parent_ids = -> {
    Parent.find_each.select do |parent|
      [parent.address, parent.letterbox_name].any? { |text| text&.match?(ApplicationRecord::REGEX_FORBIDDEN_ADDRESS_CHARACTERS) }
    end.map(&:id)
  }

  desc 'Liste les parents dont l\'adresse contient des caractères interdits, avec la correction prévue'
  task list_forbidden_address_characters: :environment do
    parent_ids = concerned_parent_ids.call
    puts "#{parent_ids.size} parent(s) concerné(s)"

    Parent.where(id: parent_ids).find_each do |parent|
      puts "Parent ##{parent.id}"
      puts "  adresse : #{parent.address.inspect} -> #{clean.call(parent.address).inspect}"
      puts "  nom sur la boîte aux lettres : #{parent.letterbox_name.inspect} -> #{clean.call(parent.letterbox_name).inspect}"
    end
  end

  desc 'Retire les caractères interdits des adresses parents'
  task strip_forbidden_address_characters: :environment do
    abort 'ERREUR : tâche réservée à la production' unless Rails.env.production?

    parent_ids = concerned_parent_ids.call
    puts "#{parent_ids.size} parent(s) concerné(s)"

    parent_ids.each do |parent_id|
      # Recharger : la copie d'adresse vers l'autre parent a pu le nettoyer entre-temps.
      parent = Parent.find(parent_id)
      parent.address = clean.call(parent.address)
      parent.letterbox_name = clean.call(parent.letterbox_name)
      next unless parent.changed?

      parent.save(validate: false)
      puts "Parent ##{parent.id} corrigé"
    end
  end
end
