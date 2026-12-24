require 'rails_helper'
require 'sidekiq/capsule'

RSpec.describe SidekiqLowQueueCapsule do
  let(:config) do
    Sidekiq::Config.new.tap { |sidekiq_config| sidekiq_config.queues = %w[default mailers low] }
  end

  context 'with a concurrency for the low queue' do
    before { described_class.configure(config, '2') }

    it 'takes the low queue out of the default capsule' do
      expect(config.queues).to eq(%w[default mailers])
    end

    it 'processes the low queue in its own capsule with its own threads' do
      capsule = config.capsules.fetch('low')

      expect(capsule.queues).to eq(%w[low])
      expect(capsule.concurrency).to eq(2)
    end
  end

  # Sans variable, le comportement reste celui d'avant : pas de threads en plus,
  # donc pas de connexions base de données en plus.
  context 'without a concurrency for the low queue' do
    before { described_class.configure(config, nil) }

    it 'leaves the low queue in the default capsule' do
      expect(config.queues).to eq(%w[default mailers low])
      expect(config.capsules.keys).to eq(%w[default])
    end
  end
end
