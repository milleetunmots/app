# Rattrape en un seul appel à l'API DLR de Spot Hit les accusés SMS perdus d'une
# campagne : chaque event prend le statut du reçu de son destinataire.
class Event::ReconcileSmsCampaignStatusesService

  include JsonResponseConcern

  def initialize(campaign_id:)
    @campaign_id = campaign_id
  end

  def call
    response = HTTP.post('https://www.spot-hit.fr/api/dlr', form: { 'key' => ENV.fetch('SPOT_HIT_API_KEY', nil), 'id' => @campaign_id })
    receipts = parse_json_response(response)
    return report_unusable(response, receipts) unless usable?(receipts)

    statuses = statuses_by_phone(receipts)
    Events::TextMessage.sent_by_app_text_messages
                       .where(spot_hit_message_id: @campaign_id, related_type: 'Parent')
                       .includes(:related)
                       .find_each do |text_message|
      status = statuses[text_message.related&.phone_number]
      text_message.advance_spot_hit_status!(status) unless status.nil?
    end
  end

  private

  # L'API renvoie un tableau de reçus `[numéro, statut, ...]` ; un objet
  # `{ numéro => statut }` se parcourt de la même façon. Un corps vide n'est pas
  # une campagne « tout en échec » mais une campagne pas encore distribuée.
  def usable?(receipts)
    (receipts.is_a?(Array) || (receipts.is_a?(Hash) && !receipts.key?('erreurs'))) && receipts.present?
  end

  def statuses_by_phone(receipts)
    receipts.each_with_object({}) do |(phone_number, status), statuses|
      phone = Phonelib.parse(phone_number.to_s).e164
      status = Integer(status.to_s, exception: false)
      statuses[phone] = status if phone.present? && Event::UpdateTextMessageStatusService::SMS_STATUSES.cover?(status)
    end
  end

  def report_unusable(response, receipts)
    Rollbar.error(
      'Event::ReconcileSmsCampaignStatusesService: réponse DLR inexploitable',
      campaign_id: @campaign_id,
      response: json_error_message(response, receipts)
    )
  end
end
