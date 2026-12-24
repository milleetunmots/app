require 'rails_helper'

RSpec.describe Events::TextMessage::UpdateTextMessageStatusJob, type: :job do
  subject { described_class }

  describe '#perform_later' do
    it 'enqueues the job on the low priority queue' do
      ActiveJob::Base.queue_adapter = :test
      expect {
        subject.perform_later('message-id', 'status')
      }.to have_enqueued_job(described_class).on_queue('low').exactly(:once)
    end
  end

  describe '#perform' do
    let(:service) { instance_double(Event::UpdateTextMessageStatusService, call: nil) }

    before { allow(Event::UpdateTextMessageStatusService).to receive(:new).and_return(service) }

    it 'passes the recipient number to the service' do
      subject.perform_now('245174', '1', '0612345678')

      expect(Event::UpdateTextMessageStatusService).to have_received(:new).with(message_id_from_spot_hit: '245174', status: '1', phone_number: '0612345678')
    end

    # Jobs mis en file avant le déploiement, sans numéro.
    it 'still runs a job enqueued without the recipient number' do
      subject.perform_now('245174', '1')

      expect(Event::UpdateTextMessageStatusService).to have_received(:new).with(message_id_from_spot_hit: '245174', status: '1', phone_number: nil)
    end
  end
end
