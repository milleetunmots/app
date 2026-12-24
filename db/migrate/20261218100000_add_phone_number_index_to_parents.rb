class AddPhoneNumberIndexToParents < ActiveRecord::Migration[7.0]

  # Les webhooks Spot Hit (accusés SMS et RCS, réponses, STOP) retrouvent le
  # parent par son numéro E.164, à chaque appel : sans index, chacun parcourait
  # toute la table. Non unique : un numéro peut appartenir à plusieurs parents.
  disable_ddl_transaction!

  def change
    add_index :parents, :phone_number, algorithm: :concurrently
  end
end
