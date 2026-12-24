# Applique un accusé de réception SMS de Spot Hit.
#
# Une campagne Spot Hit porte un seul `id_message`, partagé par un event par
# parent destinataire. Spot Hit envoie un accusé par destinataire, avec son
# `numero` : seul l'event de ce destinataire change. La campagne n'est jamais
# relue en entier ici ; les accusés perdus sont rattrapés une fois par campagne
# par Events::TextMessage::ReconcileSmsCampaignsJob.
class Event::UpdateTextMessageStatusService

  # 0 En attente, 1 Livré, 2 Envoyé, 3 En cours, 4 Échec, 5 Expiré.
  SMS_STATUSES = (0..5)

  def initialize(message_id_from_spot_hit:, status:, phone_number: nil)
    @message_id = message_id_from_spot_hit
    @raw_status = status
    @phone_number = phone_number
  end

  def call
    status = Integer(@raw_status.to_s, exception: false)
    unless SMS_STATUSES.cover?(status)
      Rollbar.error('Event::UpdateTextMessageStatusService: statut inconnu', message_id: @message_id, status: @raw_status)
      return
    end

    text_messages.each { |text_message| text_message.advance_spot_hit_status!(status) }
  end

  private

  def text_messages
    campaign_messages = Events::TextMessage.sent_by_app_text_messages.where(spot_hit_message_id: @message_id)
    return single_recipient_messages(campaign_messages) if @phone_number.blank?

    phone = Phonelib.parse(@phone_number).e164
    messages = campaign_messages.where(related_type: 'Parent', related_id: Parent.where(phone_number: phone).select(:id)).to_a
    Rollbar.error('Event::UpdateTextMessageStatusService: destinataire introuvable dans la campagne', message_id: @message_id, phone_number: phone) if messages.empty? && campaign_messages.exists?
    messages
  end

  # Sans numéro, l'accusé ne désigne un event que si la campagne n'en a qu'un.
  def single_recipient_messages(campaign_messages)
    messages = campaign_messages.limit(2).to_a
    messages.one? ? messages : []
  end
end
