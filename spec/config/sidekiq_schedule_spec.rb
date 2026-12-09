require 'rails_helper'

RSpec.describe 'Planification du traitement des doublons' do
  def sidekiq_config
    YAML.load_file(Rails.root.join('config/sidekiq.yml'), permitted_classes: [Symbol])
  end

  def handle_duplicate_schedule
    sidekiq_config[:scheduler][:schedule]['handle_duplicate_job']
  end

  # sidekiq-scheduler ignore la clé :timezone: ; sans TZ dans l'ENV, rufus suit config.time_zone
  def next_run_after(time)
    Fugit::Cron.parse("#{handle_duplicate_schedule['cron']} #{Time.zone.name}").next_time(time).to_t
  end

  def paris_time(*args)
    Time.find_zone('Europe/Paris').local(*args)
  end

  it 'lance le job de traitement des doublons' do
    schedule = handle_duplicate_schedule

    expect(schedule['class']).to eq('Child::HandleDuplicateJob')
  end

  [
    ['le lundi', [2027, 1, 11, 7, 0], [2027, 1, 12, 6, 0]],
    ['le samedi', [2027, 1, 16, 7, 0], [2027, 1, 17, 6, 0]],
    ['le dimanche', [2027, 1, 17, 7, 0], [2027, 1, 18, 6, 0]]
  ].each do |day, now, expected|
    context "#{day} à 7h" do
      it 'prévoit le prochain passage le lendemain à 6h' do
        next_run = next_run_after(paris_time(*now))

        expect(next_run).to eq(paris_time(*expected))
      end
    end
  end

  context "quand un parent s'inscrit à 5h59" do
    it 'prévoit le prochain passage le jour même à 6h' do
      next_run = next_run_after(paris_time(2027, 1, 13, 5, 59))

      expect(next_run).to eq(paris_time(2027, 1, 13, 6, 0))
    end
  end

  context "quand un parent s'inscrit à 6h01" do
    it 'prévoit le prochain passage le lendemain à 6h' do
      next_run = next_run_after(paris_time(2027, 1, 13, 6, 1))

      expect(next_run).to eq(paris_time(2027, 1, 14, 6, 0))
    end
  end
end
