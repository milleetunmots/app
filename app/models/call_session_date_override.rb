# == Schema Information
#
# Table name: call_session_date_overrides
#
#  id            :bigint           not null, primary key
#  call_session  :integer          not null
#  end_date      :date             not null
#  start_date    :date             not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  admin_user_id :bigint           not null
#  group_id      :bigint           not null
#
# Indexes
#
#  index_call_session_date_overrides_on_admin_user_id  (admin_user_id)
#  index_call_session_date_overrides_on_group_id       (group_id)
#  index_call_session_date_overrides_on_trio           (admin_user_id,group_id,call_session) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (admin_user_id => admin_users.id)
#  fk_rails_...  (group_id => groups.id)
#
class CallSessionDateOverride < ApplicationRecord

  CALL_SESSIONS = [0, 1, 2, 3].freeze

  belongs_to :admin_user
  belongs_to :group

  validates :call_session,
            presence: true,
            inclusion: { in: CALL_SESSIONS },
            uniqueness: { scope: %i[admin_user_id group_id] }
  validates :start_date, :end_date, presence: true
  validate :start_date_before_or_equal_end_date
  validate :dates_within_group_call_session
  validate :start_date_not_before_minimum

  # Le SMS de prise de RDV part au plus tôt le lendemain de la modification.
  def self.minimum_start_date
    Time.zone.today + (Parent::SendBeforeCallsMessageDailyService::SMS_OFFSET_DAYS + 1).days
  end

  def resettable?
    session_start_date.blank? || session_start_date >= self.class.minimum_start_date
  end

  def locked?
    current_start_date = start_date_in_database || session_start_date
    current_start_date.present? && current_start_date < self.class.minimum_start_date
  end

  private

  def session_start_date
    group&.read_attribute("call#{call_session}_start_date")
  end

  def start_date_not_before_minimum
    minimum = self.class.minimum_start_date
    return if start_date.blank? || start_date >= minimum

    errors.add(:base, :invalid, message: "La plage de RDV ne peut pas commencer avant le #{minimum.strftime('%d/%m/%Y')}.")
  end

  def start_date_before_or_equal_end_date
    return if start_date.blank? || end_date.blank?

    errors.add(:base, :invalid, message: 'La date de fin doit être après la date de début.') if start_date > end_date
  end

  def dates_within_group_call_session
    return if group.blank? || call_session.blank? || !CALL_SESSIONS.include?(call_session)

    group_start = group.send(:"call#{call_session}_start_date")
    group_end = group.send(:"call#{call_session}_end_date")

    if start_date.present? && group_start.present? && start_date < group_start
      errors.add(:base, :invalid, message: " La plage de RDV ne peut pas commencer avant le début de la session d’appel.")
    end

    if end_date.present? && group_end.present? && end_date > group_end
      errors.add(:base, :invalid, message: "La plage de RDV ne peut pas se terminer après la fin de la session d'appel.")
    end
  end
end
