require 'rails_helper'

RSpec.describe Child::CreateService do
  let(:birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }
  let(:parent1_attributes) {
    {
      letterbox_name: Faker::Name.name,
      address: Faker::Address.street_address,
      postal_code: '75020', # fixe : un code postal 97xxx (outre-mer) est refusé par le service, ce qui rendait le test aléatoire
      city_name: Faker::Address.city,
      first_name: Faker::Name.first_name,
      last_name: Faker::Name.last_name,
      phone_number: "066#{Faker::Number.number(digits: 7)}",
      gender: 'f'
    }
  }

  let(:registration_origin) { nil }
  let(:parent2_attributes) { {} }
  let(:siblings_attributes) { [] }

  let(:attributes) {
    {
      gender: "",
      first_name: Faker::Name.first_name,
      last_name: Faker::Name.last_name,
      "birthdate(3i)" => birthdate.day.to_s,
      "birthdate(2i)" => birthdate.month.to_s,
      "birthdate(1i)" => birthdate.year.to_s
    }
  }

  let(:source) { FactoryBot.create(:source) }

  let(:source_attributes) {
    {
      source_id: source.id,
      details: "",
      registration_department: source.department,
    }
  }

  subject {
    Child::CreateService.new(
      attributes,
      siblings_attributes,
      parent1_attributes,
      parent2_attributes,
      registration_origin,
      source_attributes
    )
  }

  context "when params are valid" do
    context "when registration_origin = 3" do
      let(:registration_origin) { 3 }

      # `allow` et non `expect` : plusieurs envois du parcours d'inscription
      # lisent maintenant `errors` pour les remonter à Rollbar, et
      # `expect_any_instance_of` n'admet qu'une seule instance réceptrice.
      before { allow_any_instance_of(SpotHit::SendSmsService).to receive(:errors).and_return([]) }

      it "adds 'inscription3' tag" do
        child_count = Child.count
        subject.call
        expect(Child.count).to eq(child_count + 1)
        expect(subject.child.tag_list).to include "inscription3"
      end
    end

    context "when registration_origin = 2" do
      let(:registration_origin) { 2 }

      # `allow` et non `expect` : plusieurs envois du parcours d'inscription
      # lisent maintenant `errors` pour les remonter à Rollbar, et
      # `expect_any_instance_of` n'admet qu'une seule instance réceptrice.
      before { allow_any_instance_of(SpotHit::SendSmsService).to receive(:errors).and_return([]) }

      it "adds 'inscriptioncaf' tag" do
        child_count = Child.count
        subject.call
        expect(Child.count).to eq(child_count + 1)
        expect(subject.child.tag_list).to include "inscriptioncaf"
      end
    end

    context "when registration_origin is not 2 or 3" do
      let(:registration_origin) { nil }

      it "does not send a sms" do
        child_count = Child.count
        subject.call
        expect(Child.count).to eq(child_count + 1)
        expect_any_instance_of(SpotHit::SendSmsService).not_to receive(:call)
      end
    end

    context "when there are 2 parents" do
      let(:parent2_attributes) {
        {
          first_name: Faker::Name.first_name,
          last_name: Faker::Name.last_name,
          phone_number: "066#{Faker::Number.number(digits: 7)}",
          gender: 'm'
        }
      }

      it "sets should_contact_parent2 to true" do
        expect(subject.call.child.should_contact_parent2).to be true
      end
    end

    context "when only the second parent is filled" do
      let(:parent2_attributes) {
        {
          first_name: Faker::Name.first_name,
          last_name: Faker::Name.last_name,
          phone_number: "066#{Faker::Number.number(digits: 7)}",
          gender: 'm'
        }
      }
      let(:parent1_attributes) { {} }

      it "sets the second parent as first parent" do
        expect(subject.call.child.parent1.first_name).to eq NameFormatConcern.format_first_name(parent2_attributes[:first_name])
        expect(subject.call.child.parent1.last_name).to eq NameFormatConcern.format_last_name(parent2_attributes[:last_name])
        expect(subject.call.child.parent2).to be nil
      end
    end

    context "quand seul le sexe du parent 2 est renseigné" do
      let(:parent2_attributes) { { first_name: "", last_name: "", phone_number: "", gender: "m" } }

      it "inscrit l'enfant avec un seul parent" do
        child = subject.call.child

        expect(child.errors).to be_empty
        expect(child).to be_persisted
        expect(child.parent2).to be_nil
        expect(child.should_contact_parent2).to be false
      end
    end

    context "quand le parent 2 est commencé sans sexe" do
      let(:parent2_attributes) { { first_name: "Karim", last_name: "Benali", phone_number: "" } }

      it "ne reprend pas le sexe du parent 1" do
        child = subject.call.child

        expect(child).not_to be_persisted
        expect(child.parent1.gender).to eq("f")
        expect(child.parent2.gender).to be_blank
      end

      it "reprend l'adresse du parent 1" do
        child = subject.call.child

        expect(child.parent2.postal_code).to eq("75020")
        expect(child.parent2.address).to eq(parent1_attributes[:address])
      end
    end

    context "when there are siblings" do
      let(:first_sibling_birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }
      let(:second_sibling_birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }

      let(:parent2_attributes) {
        {
          first_name: Faker::Name.first_name,
          last_name: Faker::Name.last_name,
          phone_number: "066#{Faker::Number.number(digits: 7)}",
          gender: 'm'
        }
      }
      let(:siblings_attributes) {
        [
          {
            gender: "",
            first_name: Faker::Name.first_name,
            last_name: Faker::Name.last_name,
            "birthdate(3i)" => first_sibling_birthdate.day.to_s,
            "birthdate(2i)" => first_sibling_birthdate.month.to_s,
            "birthdate(1i)" => first_sibling_birthdate.year.to_s
          },
          {
            gender: "",
            first_name: Faker::Name.first_name,
            last_name: Faker::Name.last_name,
            "birthdate(3i)" => second_sibling_birthdate.day.to_s,
            "birthdate(2i)" => second_sibling_birthdate.month.to_s,
            "birthdate(1i)" => second_sibling_birthdate.year.to_s
          }
        ]
      }

      it "creates siblings and add them on same child_support" do
        expect(subject.call.child.child_support.children.count).to eq 3
      end
    end

    context 'quand les deux parents ont le même numéro' do
      let(:parent1_attributes) do
        {
          letterbox_name: Faker::Name.name,
          address: Faker::Address.street_address,
          postal_code: '75020',
          city_name: Faker::Address.city,
          first_name: 'Alex',
          last_name: 'Martin',
          phone_number: '06 12 34 56 78',
          gender: 'f'
        }
      end
      let(:parent2_attributes) { { first_name: 'Sam', last_name: 'Martin', phone_number: '06 12 34 56 78', gender: 'm' } }

      it "inscrit l'enfant sans contacter le parent 2" do
        child = subject.call.child

        expect(child).to be_persisted
        expect(child.reload).to have_attributes(should_contact_parent1: true, should_contact_parent2: false)
      end

      context 'avec une fratrie' do
        let(:siblings_attributes) do
          [
            {
              gender: '',
              first_name: 'Tom',
              last_name: 'Martin',
              'birthdate(3i)' => birthdate.day.to_s,
              'birthdate(2i)' => birthdate.month.to_s,
              'birthdate(1i)' => birthdate.year.to_s
            }
          ]
        end

        it 'ne contacte le parent 2 pour aucun enfant de la fratrie' do
          child = subject.call.child

          expect(child.child_support.children.pluck(:should_contact_parent2)).to eq([false, false])
        end
      end
    end
  end

  context "when params are not valid" do
    context "when child attributes are not valid" do
      let(:attributes) { super().merge(first_name: nil, last_name: nil) }

      it "does not create child" do
        child_count = Child.count
        subject.call
        expect(Child.count).to eq(child_count)
        expect(subject.child).not_to be_valid
      end

      context "when registration_origin = 2" do
        let(:registration_origin) { 2 }

        it "does not send sms" do
          expect_any_instance_of(SpotHit::SendSmsService).not_to receive(:call)
        end
      end

      context "when registration_origin = 3" do
        let(:registration_origin) { 3 }

        it "does not send sms" do
          expect_any_instance_of(SpotHit::SendSmsService).not_to receive(:call)
        end
      end

      context "when parents attributes are not valid" do
        let(:parent1_attributes) { super().merge(first_name: '') }

        it "does not create child" do
          child_count = Child.count
          subject.call
          expect(Child.count).to eq(child_count)
          expect(subject.child).not_to be_valid
        end

        context "when registration_origin = 2" do
          let(:registration_origin) { 2 }

          it "does not send sms" do
            subject.call
            expect_any_instance_of(SpotHit::SendSmsService).not_to receive(:call)
          end
        end
      end

      context "when there are no parents" do
        let(:parent1_attributes) { {} }

        it "does not create child" do
          child_count = Child.count
          subject.call
          expect(Child.count).to eq(child_count)
          expect(subject.child).not_to be_valid
        end

        context "when registration_origin = 2" do
          let(:registration_origin) { 2 }

          it "does not send sms" do
            subject.call
            expect_any_instance_of(SpotHit::SendSmsService).not_to receive(:call)
          end
        end
      end

      context "when siblings are not valid" do
        let(:first_sibling_birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }
        let(:second_sibling_birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }

        let(:siblings_attributes) {
          [
            {
              gender: '',
              first_name: '',
              last_name: '',
              "birthdate(3i)" => first_sibling_birthdate.day.to_s,
              "birthdate(2i)" => first_sibling_birthdate.month.to_s,
              "birthdate(1i)" => first_sibling_birthdate.year.to_s
            },
            {
              gender: '',
              first_name: Faker::Name.first_name,
              last_name: Faker::Name.last_name,
              "birthdate(3i)" => second_sibling_birthdate.day.to_s,
              "birthdate(2i)" => second_sibling_birthdate.month.to_s,
              "birthdate(1i)" => second_sibling_birthdate.year.to_s
            }
          ]
        }

        it "does not create child" do
          child_count = Child.count
          subject.call
          expect(Child.count).to eq(child_count)
          expect(subject.child).not_to be_valid
        end

        context "when registration_origin = 2" do
          let(:registration_origin) { 2 }

          it "does not send sms" do
            subject.call
            expect_any_instance_of(SpotHit::SendSmsService).not_to receive(:call)
          end
        end
      end
    end
  end

  describe 'inscription refusée par le filtre diplôme' do
    let(:registration_origin) { 4 }
    let(:parent1_attributes) { super().merge(degree_level_at_registration: 'bac+5', degree_country_at_registration: 'france') }

    def campaigns
      WebMock::RequestRegistry.instance.requested_signatures.hash.keys.select { |signature| signature.uri.path.start_with?('/api/envoyer/') }
    end

    it "passe l'enfant en « Non accompagné » et programme le message du trio de non-accompagnement" do
      video = FactoryBot.create(:media_video, name: 'Conseils langage')
      FactoryBot.create(:media_text_messages_bundle, name: 'Message de non-accompagnement', body1: 'Voici nos conseils : {URL}', body2: nil, body3: nil, link1: video)
                .update_column(:key, 'non_accompagnement')

      subject.call

      expect(subject.child.group_status).to eq 'not_supported'
      expect(campaigns.size).to eq(1)
    end

    it "passe l'enfant en « Non accompagné » sans rien programmer et signale le trio introuvable" do
      expect(Rollbar).to receive(:error).with(a_string_including('Message de non-accompagnement', 'non_accompagnement'), anything)

      subject.call

      expect(subject.child.group_status).to eq 'not_supported'
      expect(campaigns).to be_empty
    end
  end

  # Les inscriptions arrivant via une URL proposée par une IA générative ne sont
  # ni financées ni ciblées : elles doivent être écartées dès l'inscription.
  describe "inscription issue d'une IA générative" do
    let(:registration_origin) { 2 }

    before { allow_any_instance_of(SpotHit::SendSmsService).to receive(:errors).and_return([]) }

    context "quand utm_source désigne une IA" do
      let(:attributes) { super().merge(tag_list: ['utm_source=chatgpt.com']) }

      it "passe l'enfant en « Non accompagné »" do
        subject.call
        expect(subject.child.group_status).to eq 'not_supported'
      end

      it "n'envoie pas le SMS de bienvenue" do
        expect(Child::SendInitialFormSmsJob).not_to receive(:set)
        subject.call
      end
    end

    %w[claude.ai gemini.google.com ChatGPT.com chatgpt].each do |utm_source|
      context "quand utm_source vaut #{utm_source}" do
        let(:attributes) { super().merge(tag_list: ["utm_source=#{utm_source}"]) }

        it "passe l'enfant en « Non accompagné »" do
          subject.call
          expect(subject.child.group_status).to eq 'not_supported'
        end
      end
    end

    context "quand seul src_url porte l'information" do
      let(:attributes) {
        super().merge(src_url: 'https://1001mots.org/inscription?utm_source=chatgpt.com')
      }

      it "passe l'enfant en « Non accompagné »" do
        subject.call
        expect(subject.child.group_status).to eq 'not_supported'
      end
    end

    context "quand utm_source est une source légitime" do
      let(:attributes) { super().merge(tag_list: ['utm_source=caf01']) }

      it "n'écarte pas l'enfant" do
        subject.call
        expect(subject.child.group_status).not_to eq 'not_supported'
      end

      it "envoie toujours le SMS de bienvenue" do
        expect(Child::SendInitialFormSmsJob).to receive(:set).and_return(double(perform_later: true))
        subject.call
      end
    end

    context "quand aucun utm_source n'est présent" do
      it "n'écarte pas l'enfant" do
        subject.call
        expect(subject.child.group_status).not_to eq 'not_supported'
      end
    end

    # La fratrie partage l'inscription : elle est écartée avec l'enfant, quelle
    # que soit l'origine (le filtre diplôme, lui, ne la propage qu'en origine 4).
    context 'avec une fratrie' do
      let(:sibling_birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }
      let(:siblings_attributes) do
        [
          {
            gender: '',
            first_name: Faker::Name.first_name,
            last_name: Faker::Name.last_name,
            'birthdate(3i)' => sibling_birthdate.day.to_s,
            'birthdate(2i)' => sibling_birthdate.month.to_s,
            'birthdate(1i)' => sibling_birthdate.year.to_s
          }
        ]
      end

      context 'quand utm_source désigne une IA' do
        let(:attributes) { super().merge(tag_list: ['utm_source=chatgpt.com']) }

        it 'passe aussi la fratrie en « Non accompagné »' do
          subject.call
          expect(subject.child.siblings.where.not(id: subject.child.id).pluck(:group_status)).to all(eq 'not_supported')
        end
      end

      context 'quand utm_source est une source légitime' do
        let(:attributes) { super().merge(tag_list: ['utm_source=caf01']) }

        it "n'écarte pas la fratrie" do
          subject.call
          expect(subject.child.siblings.pluck(:group_status)).not_to include 'not_supported'
        end
      end
    end
  end

  describe "messages d'inscription lus dans leur trio" do
    around { |example| travel_to(Time.zone.parse('2027-03-02 10:00')) { example.run } }

    let(:registration_messages) { instance_double(Child::ProgramRegistrationMessagesService, errors: []) }

    before do
      allow(Child::ProgramRegistrationMessagesService).to receive(:new).and_return(registration_messages)
      allow(registration_messages).to receive(:call).and_return(registration_messages)
      allow(registration_messages).to receive(:send_questionnaire).and_return(registration_messages)
    end

    context "par le formulaire d'origine 4" do
      let(:registration_origin) { 4 }
      let(:parent1_attributes) { super().merge(degree_level_at_registration: 'bac', degree_country_at_registration: 'france') }

      it "programme l'invitation au questionnaire 2 h après, pour le parent 1 seulement" do
        job = double(perform_later: true)
        expect(Child::SendInitialFormSmsJob).to receive(:set).with(wait: 2.hours).and_return(job)

        subject.call

        expect(job).to have_received(:perform_later).with(subject.child.parent1_id)
      end
    end

    context "par le formulaire d'origine 3" do
      let(:registration_origin) { 3 }

      it "programme l'invitation au questionnaire à 18 h le jour même" do
        subject.call

        expect(registration_messages).to have_received(:send_questionnaire).with(at: Time.zone.parse('2027-03-02 18:00'))
      end
    end

    it "programme l'invitation Instagram 3 jours plus tard à 18 h, avec le prénom de l'enfant inscrit" do
      subject.call

      expect(registration_messages).to have_received(:call)
        .with(:instagram, at: Time.zone.parse('2027-03-05 18:00'), variables: { 'PRENOM_ENFANT' => subject.child.first_name })
    end

    it "envoie la confirmation eval25 à la place du questionnaire pour la source CAF93 pendant l'eval25" do
      previous = ENV.to_h.slice('EVAL25', 'CAF93')
      source.update!(name: 'CAF 93')
      ENV['EVAL25'] = 'true'
      ENV['CAF93'] = 'CAF 93'

      subject.call

      expect(registration_messages).to have_received(:call).with(:eval25)
    ensure
      %w[EVAL25 CAF93].each { |key| previous.key?(key) ? ENV[key] = previous[key] : ENV.delete(key) }
    end
  end
end
