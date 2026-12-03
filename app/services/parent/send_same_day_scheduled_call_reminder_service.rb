class Parent::SendSameDayScheduledCallReminderService

  BUNDLE = ['Rappel de RDV — jour J (~2h avant)', 'rappel_rdv_jour_j'].freeze

  attr_reader :errors

  def initialize
    @errors = []
    @scheduled_calls = ScheduledCall.scheduled.where(scheduled_at: 2.hours.from_now...3.hours.from_now)
    @recipients = @scheduled_calls.map { |scheduled_call| "parent.#{scheduled_call.parent_id}" }
  end

  def call
    return self if @scheduled_calls.empty?

    bundle = find_bundle
    return self unless bundle

    service = ProgramAutomaticMessageService.new(
      Time.zone.now.strftime('%d-%m-%Y'),
      Time.zone.now.hour < 8 ? '08:00' : Time.zone.now.strftime('%H:%M'),
      @recipients,
      bundle.body1,
      bundle.rcs_media_id_to_send(1),
      bundle.redirection_target_id(1),
      automatic_message_key: BUNDLE.last, recipient_variables: recipient_variables
    ).call
    @errors << { service: 'SendSameDayScheduledCallReminderService', message: 'La programmation du message a échoué', errors: service.errors } if service.errors.any?
    self
  end

  private

  def find_bundle
    name, key = BUNDLE
    bundle = Media::TextMessagesBundle.find_automatic(name: name, key: key)
    @errors << Media::TextMessagesBundle.missing_message(name: name, key: key) unless bundle
    bundle
  end

  # Le RDV rappelé, pas le dernier RDV à venir que retiendrait ProgramMessageService.
  def recipient_variables
    @scheduled_calls.group_by(&:parent_id).transform_values do |scheduled_calls|
      scheduled_call = scheduled_calls.min_by(&:scheduled_at)
      {
        'RDV_CALENDLY_SCHEDULED_AT_HOUR' => scheduled_call.scheduled_at.strftime('%H:%M'),
        'RDV_CALENDLY_CANCEL_URL' => scheduled_call.cancel_url.to_s
      }
    end
  end
end
