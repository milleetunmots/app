module Events
  class TextMessage

    # Filet de sécurité des accusés SMS : chaque campagne est relue une seule
    # fois chez Spot Hit, quand ses statuts sont devenus définitifs (les
    # opérateurs retentent la livraison pendant 48 h). Lancé chaque nuit, le job
    # couvre les envois d'il y a trois jours, journée entière.
    class ReconcileSmsCampaignsJob < ApplicationJob

      queue_as :low

      # Livré, Échec, Expiré, Lu.
      FINAL_STATUSES = [1, 4, 5, 6].freeze

      def perform
        campaign_ids.each do |campaign_id|
          Event::ReconcileSmsCampaignStatusesService.new(campaign_id: campaign_id).call
          sleep(1)
        rescue StandardError => e
          Rollbar.error(e, 'Events::TextMessage::ReconcileSmsCampaignsJob', campaign_id: campaign_id)
        end
      end

      private

      def campaign_ids
        sent_on = 3.days.ago.to_date
        Events::TextMessage.sent_by_app_text_messages
                           .where(occurred_at: sent_on.all_day)
                           .where.not(spot_hit_message_id: nil)
                           .where.not(spot_hit_status: FINAL_STATUSES)
                           .distinct
                           .pluck(:spot_hit_message_id)
      end
    end
  end
end
