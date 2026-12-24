module Events
  class TextMessage
    class UpdateTextMessageStatusJob < ApplicationJob
      queue_as :low

      # phone_number optionnel : les jobs mis en file avant son ajout n'en ont pas.
      def perform(message_id_from_spot_hit, status, phone_number = nil)
        Event::UpdateTextMessageStatusService.new(message_id_from_spot_hit: message_id_from_spot_hit, status: status, phone_number: phone_number).call
      end
    end
  end
end
