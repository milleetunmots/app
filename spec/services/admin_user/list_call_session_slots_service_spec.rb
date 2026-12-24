require 'rails_helper'

RSpec.describe AdminUser::ListCallSessionSlotsService do
  describe '#call' do
    [
      ['13/11/2026', '02/11/2026', '12/11/2026', :past],
      ['13/11/2026', '02/11/2026', '22/11/2026', :in_progress],
      ['13/11/2026', '13/11/2026', '03/12/2026', :in_progress],
      ['12/11/2026', '13/11/2026', '03/12/2026', :upcoming],
      ['29/11/2026', '09/11/2026', '29/11/2026', :in_progress],
      ['30/11/2026', '09/11/2026', '29/11/2026', :past],
      ['13/11/2026', '30/11/2026', '20/12/2026', :upcoming]
    ].each do |day, start_date, end_date, section|
      context "le #{day}, pour une session de cohorte du #{start_date} au #{end_date}" do
        it "range la session dans la section #{section}" do
          travel_to Date.parse(day)
          admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
          group = FactoryBot.create(:group)
          group.update!(call1_start_date: Date.parse(start_date), call1_end_date: Date.parse(end_date))
          FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)

          slots = described_class.new(admin_user: admin_user).call.slots

          expect(slots.find { |slot| slot[:group] == group && slot[:call_session] == 1 }[:section]).to eq(section)
        end
      end
    end

    context "quand l'accompagnante suit deux familles d'une cohorte" do
      it 'compte ses familles de la cohorte' do
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        2.times { FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user) }
        FactoryBot.create(:child, group: group, group_status: 'active')

        slots = described_class.new(admin_user: admin_user).call.slots

        expect(slots.pluck(:families_count).uniq).to eq([2])
      end
    end

    context "quand une cohorte n'a que des souhaits de positionnement" do
      it 'retourne ses sessions avec le nombre de familles souhaitées et aucune famille suivie' do
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group, is_programmed: false)
        admin_user.update!(group_subscriptions: { group.id.to_s => 12 })

        slots = described_class.new(admin_user: admin_user).call.slots

        expect(slots.pluck(:group).uniq).to eq([group])
        expect(slots.pluck(:families_count).uniq).to eq([0])
        expect(slots.pluck(:estimated_families_count).uniq).to eq([12])
      end
    end

    context 'quand une session de la cohorte n\'a pas de date de début' do
      it 'ne retourne pas cette session' do
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call3_start_date: nil, call3_end_date: nil)
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)

        slots = described_class.new(admin_user: admin_user).call.slots

        expect(slots.pluck(:call_session)).to contain_exactly(0, 1, 2)
      end
    end

    context "quand l'accompagnante a enregistré une plage" do
      it 'retourne la plage enregistrée, et une plage égale à la session sinon' do
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)
        override = FactoryBot.create(:call_session_date_override, admin_user: admin_user, group: group, call_session: 2)

        slots = described_class.new(admin_user: admin_user).call.slots

        expect(slots.find { |slot| slot[:call_session] == 2 }[:override]).to eq(override)
        unsaved = slots.find { |slot| slot[:call_session] == 1 }[:override]
        expect(unsaved).not_to be_persisted
        expect([unsaved.start_date, unsaved.end_date]).to eq([group.call1_start_date, group.call1_end_date])
      end
    end

    [
      [Time.zone.local(2026, 11, 13, 23), false],
      [Time.zone.local(2026, 11, 14, 10), true]
    ].each do |moment, locked|
      context "le #{I18n.l(moment, format: '%d/%m/%Y à %Hh')}, pour une plage qui commence le 17/11/2026" do
        it "fixe la date limite au 13/11/2026 et #{locked ? 'bloque' : 'laisse modifiable'} la plage" do
          travel_to moment
          admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
          group = FactoryBot.create(:group)
          group.update!(call0_start_date: Date.new(2026, 11, 17), call0_end_date: Date.new(2026, 12, 7))
          FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)

          slot = described_class.new(admin_user: admin_user).call.slots.find { |s| s[:call_session].zero? }

          expect(slot[:deadline]).to eq(Date.new(2026, 11, 13))
          expect(slot[:locked]).to eq(locked)
        end
      end
    end

    [
      [Date.new(2026, 11, 30), Date.new(2026, 11, 26), Date.new(2026, 11, 27)],
      [Date.new(2026, 12, 5), Date.new(2026, 12, 1), Date.new(2026, 12, 2)]
    ].each do |slot_start, deadline, sms_date|
      context "pour une plage qui commence le #{slot_start.strftime('%d/%m/%Y')} dans une session du 30/11/2026 au 20/12/2026" do
        it 'calcule la date limite et la date du SMS sur le début de la plage' do
          travel_to Date.new(2026, 11, 13)
          admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
          group = FactoryBot.create(:group)
          group.update!(call2_start_date: Date.new(2026, 11, 30), call2_end_date: Date.new(2026, 12, 20))
          FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)
          if slot_start != group.call2_start_date
            FactoryBot.create(:call_session_date_override, admin_user: admin_user, group: group, call_session: 2,
                                                           start_date: slot_start, end_date: group.call2_end_date)
          end

          slot = described_class.new(admin_user: admin_user).call.slots.find { |s| s[:call_session] == 2 }

          expect([slot[:deadline], slot[:sms_date]]).to eq([deadline, sms_date])
          expect(slot[:locked]).to be(false)
        end
      end
    end

    [
      [Date.new(2026, 11, 17), 0],
      [Date.new(2026, 11, 18), 1],
      [Date.new(2026, 11, 25), 8],
      [Date.new(2026, 11, 26), nil]
    ].each do |session_start, alert_days|
      context "le 13/11/2026, pour une session qui commence le #{session_start.strftime('%d/%m/%Y')}" do
        it "donne #{alert_days.inspect} jour(s) avant la date limite" do
          travel_to Date.new(2026, 11, 13)
          admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
          group = FactoryBot.create(:group)
          group.update!(call2_start_date: session_start, call2_end_date: session_start + 20.days)
          FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)

          slot = described_class.new(admin_user: admin_user).call.slots.find { |s| s[:call_session] == 2 }

          expect(slot[:alert_days]).to eq(alert_days)
        end
      end
    end

    context "quand la plage personnalisée est repoussée loin d'une session qui commence bientôt" do
      it 'compte les jours avant la date limite de la session' do
        travel_to Date.new(2026, 11, 13)
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call2_start_date: Date.new(2026, 11, 20), call2_end_date: Date.new(2026, 12, 10))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)
        FactoryBot.create(:call_session_date_override, admin_user: admin_user, group: group, call_session: 2,
                                                       start_date: Date.new(2026, 12, 5), end_date: Date.new(2026, 12, 10))

        slot = described_class.new(admin_user: admin_user).call.slots.find { |s| s[:call_session] == 2 }

        expect(slot[:deadline]).to eq(Date.new(2026, 12, 1))
        expect(slot[:alert_days]).to eq(3)
      end
    end

    context 'quand la date limite de la session est passée mais que la plage personnalisée reste modifiable' do
      it 'ne compte pas de jours' do
        travel_to Date.new(2026, 11, 13)
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call1_start_date: Date.new(2026, 11, 10), call1_end_date: Date.new(2026, 11, 30))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)
        FactoryBot.create(:call_session_date_override, admin_user: admin_user, group: group, call_session: 1,
                                                       start_date: Date.new(2026, 11, 20), end_date: Date.new(2026, 11, 30))

        slot = described_class.new(admin_user: admin_user).call.slots.find { |s| s[:call_session] == 1 }

        expect(slot[:locked]).to be(false)
        expect(slot[:alert_days]).to be_nil
      end
    end

    context 'quand la plage est bloquée' do
      it 'ne compte pas de jours' do
        travel_to Date.new(2026, 11, 14)
        admin_user = FactoryBot.create(:admin_user, user_role: 'caller')
        group = FactoryBot.create(:group)
        group.update!(call0_start_date: Date.new(2026, 11, 17), call0_end_date: Date.new(2026, 12, 7))
        FactoryBot.create(:child, group: group, group_status: 'active').child_support.update!(supporter: admin_user)

        slot = described_class.new(admin_user: admin_user).call.slots.find { |s| s[:call_session].zero? }

        expect(slot[:locked]).to be(true)
        expect(slot[:alert_days]).to be_nil
      end
    end

    context "quand l'accompagnante ne suit aucune famille et n'a aucun souhait" do
      it 'ne retourne aucune session' do
        admin_user = FactoryBot.create(:admin_user, user_role: 'super_admin')

        service = described_class.new(admin_user: admin_user).call

        expect(service.slots).to be_empty
        expect(service.errors).to be_empty
      end
    end
  end
end
