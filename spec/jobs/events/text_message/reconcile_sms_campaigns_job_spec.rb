require 'rails_helper'

RSpec.describe Events::TextMessage::ReconcileSmsCampaignsJob, type: :job do
  subject(:job) { described_class.new }

  # Le 18/12 à 4h30, le job couvre les envois du 15/12 : plus de 48 h ont passé,
  # les opérateurs ont cessé leurs tentatives et les statuts sont définitifs.
  let(:sent_on) { Time.zone.local(2026, 12, 15, 10) }

  before do
    travel_to Time.zone.local(2026, 12, 18, 4, 30)
    allow(job).to receive(:sleep)
    allow(Rollbar).to receive(:error)
  end

  def sms(campaign_id, attributes = {})
    FactoryBot.create(:text_message, { spot_hit_message_id: campaign_id, spot_hit_status: 2, occurred_at: sent_on }.merge(attributes))
  end

  def reconciled_campaigns
    campaigns = []
    allow(Event::ReconcileSmsCampaignStatusesService).to receive(:new) do |campaign_id:|
      campaigns << campaign_id
      instance_double(Event::ReconcileSmsCampaignStatusesService, call: nil)
    end
    job.perform
    campaigns
  end

  it 'reconciles once a campaign of the day with a non-final status' do
    sms('245174')
    sms('245174', spot_hit_status: 1)
    sms('245174', spot_hit_status: 3)

    expect(reconciled_campaigns).to eq(['245174'])
  end

  it 'skips a campaign whose statuses are all final' do
    sms('245174', spot_hit_status: 1)
    sms('245174', spot_hit_status: 4)

    expect(reconciled_campaigns).to be_empty
  end

  it 'covers the whole sending day' do
    sms('first', occurred_at: sent_on.beginning_of_day)
    sms('last', occurred_at: sent_on.end_of_day)

    expect(reconciled_campaigns).to contain_exactly('first', 'last')
  end

  it 'skips campaigns sent on another day' do
    sms('older', occurred_at: sent_on - 1.day)
    sms('newer', occurred_at: sent_on + 1.day)

    expect(reconciled_campaigns).to be_empty
  end

  it 'skips RCS and incoming messages' do
    FactoryBot.create(:text_message, spot_hit_rcs_id: 'rcs-1', spot_hit_status: 2, occurred_at: sent_on)
    sms('incoming', originated_by_app: false)

    expect(reconciled_campaigns).to be_empty
  end

  it 'goes on with the next campaign when one fails' do
    sms('broken')
    sms('245174')
    reconciled = []
    allow(Event::ReconcileSmsCampaignStatusesService).to receive(:new) do |campaign_id:|
      raise 'boom' if campaign_id == 'broken'

      reconciled << campaign_id
      instance_double(Event::ReconcileSmsCampaignStatusesService, call: nil)
    end

    job.perform

    expect(reconciled).to eq(['245174'])
    expect(Rollbar).to have_received(:error).with(an_instance_of(RuntimeError), 'Events::TextMessage::ReconcileSmsCampaignsJob', campaign_id: 'broken')
  end
end
