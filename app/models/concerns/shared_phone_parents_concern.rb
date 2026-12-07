module SharedPhoneParentsConcern
  extend ActiveSupport::Concern

  included do
    before_save :stop_contacting_parent2_sharing_parent1_phone_number, if: :should_contact_parent2?
  end

  # Normalise ici : à l'inscription, les parents ne sont pas encore enregistrés, donc pas encore normalisés
  def parents_share_phone_number?
    return false if parent2.nil?

    parent2_phone_number = Phonelib.parse(parent2.phone_number).e164
    parent2_phone_number.present? && parent2_phone_number == Phonelib.parse(parent1&.phone_number).e164
  end

  # Sans validation : d'anciennes fiches d'enfant peuvent être invalides
  def stop_contacting_parent2_sharing_parent1_phone_number!
    update_column(:should_contact_parent2, false) if parents_share_phone_number? # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def stop_contacting_parent2_sharing_parent1_phone_number
    self.should_contact_parent2 = false if parents_share_phone_number?
  end
end
