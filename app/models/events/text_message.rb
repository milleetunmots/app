# == Schema Information
#
# Table name: events
#
#  id                        :bigint           not null, primary key
#  acceptation_date          :date
#  automatic_message_key     :string
#  body                      :text
#  discarded_at              :datetime
#  is_fallback               :boolean          default(FALSE), not null
#  is_support_module_message :boolean          default(FALSE), not null
#  link_sent_substring       :string
#  message_provider          :string
#  occurred_at               :datetime
#  originated_by_app         :boolean          default(TRUE), not null
#  parent_presence           :string
#  parent_response           :string
#  rcs_error_code            :string
#  related_type              :string
#  spot_hit_status           :integer
#  subject                   :string
#  type                      :string
#  workshop_time_slot        :integer
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  aircall_message_id        :string
#  quit_group_child_id       :bigint
#  related_id                :bigint
#  spot_hit_message_id       :string
#  spot_hit_rcs_id           :string
#  workshop_id               :bigint
#
# Indexes
#
#  index_events_on_discarded_at                  (discarded_at)
#  index_events_on_quit_group_child_id           (quit_group_child_id)
#  index_events_on_related_type_and_related_id   (related_type,related_id)
#  index_events_on_spot_hit_rcs_id               (spot_hit_rcs_id)
#  index_events_on_type                          (type)
#  index_events_on_type_and_spot_hit_message_id  (type,spot_hit_message_id)
#  index_events_on_unprogrammed                  (id) WHERE (((type)::text = 'Events::TextMessage'::text) AND originated_by_app AND (spot_hit_status = 0))
#  index_events_on_workshop_id                   (workshop_id)
#
# Foreign Keys
#
#  fk_rails_...  (workshop_id => workshops.id)
#

class Events::TextMessage < Event

  PROVIDERS = %w[aircall spot_hit].freeze

  def self.automatic_message_sent?(parent:, key:, since:)
    where(related: parent, originated_by_app: true, automatic_message_key: key).exists?(occurred_at: since..)
  end

  # ---------------------------------------------------------------------------
  # validations
  # ---------------------------------------------------------------------------

  validates :body, presence: true
  validates :message_provider, inclusion: { in: PROVIDERS }, if: -> { originated_by_app }

  # ---------------------------------------------------------------------------
  # callbacks
  # ---------------------------------------------------------------------------

  before_validation :set_default_message_provider, on: :create
  after_save :tag_children, if: -> { saved_change_to_spot_hit_status? && spot_hit_status == 4 && quit_group_child_id.present? }

  # SpotHit ne garantit pas l'ordre chronologique de ses accusés : un statut moins
  # avancé que le statut courant (« Envoyé » après « Livré ») arrive en retard.
  def spot_hit_status_regression?(new_status)
    return false if spot_hit_status.nil?

    current_rank = SPOT_HIT_STATUS_ORDERED.index(SPOT_HIT_STATUS[spot_hit_status])
    current_rank > SPOT_HIT_STATUS_ORDERED.index(SPOT_HIT_STATUS[new_status])
  end

  # Applique un accusé Spot Hit sans jamais faire reculer le statut. Le verrou
  # relit la ligne : deux accusés du même destinataire traités en parallèle
  # (« En cours » puis « Livré » à quelques ms) ne s'écrasent pas.
  def advance_spot_hit_status!(new_status)
    with_lock do
      update!(spot_hit_status: new_status) unless spot_hit_status == new_status || spot_hit_status_regression?(new_status)
    end
  end

  def tag_children
    quit_group_child.tag_list += ["echec-sms-#{Time.zone.today.strftime('%Y-%m-%d')}"]
    quit_group_child.group_status = 'active' if quit_group_child.group_status == 'paused'
    quit_group_child.save!
  end

  def set_default_message_provider
    return unless originated_by_app

    self.message_provider ||= 'spot_hit'
  end
end
