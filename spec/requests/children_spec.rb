require "rails_helper"

RSpec.describe ChildrenController, type: :request do

  describe "#new" do
    it "renders new template" do
      get "/inscription"
      expect(response).to render_template(:new)
    end

    context "when URL is inscription1" do
      before { get "/inscription1" }

      it "renders specific wording" do
        expect(assigns(:child_min_birthdate)).to eq Child.min_birthdate

        expect(response.body).to include I18n.t('inscription_terms_accepted_at_label.parent')
        expect(response.body).to include I18n.t('source_label.parent')
        expect(response.body).to include I18n.t('source_details_label.parent')
      end

      it "sets session[:registration_origin]" do
        expect(session[:registration_origin]).to eq 1
      end
    end

    context "when URL is inscriptioncaf" do
      before { get "/inscriptioncaf" }

      it "renders specific wording" do
        expect(assigns(:child_min_birthdate)).to eq Child.min_birthdate
        expect(assigns(:registration_caf_detail)).to eq I18n.t('inscription_caf.details')

        expect(response.body).to include I18n.t('inscription_terms_accepted_at_label.parent')
        expect(response.body).to include I18n.t('source_label.caf')
      end

      it "sets session[:registration_origin]" do
        expect(session[:registration_origin]).to eq 2
      end
    end

    context "when URL is inscription3" do
      before { get "/inscription3" }

      it "renders specific wording" do
        expect(assigns(:child_min_birthdate)).to eq Time.zone.today - 30.months

        expect(response.body).to include I18n.t('inscription_terms_accepted_at_label.pro')
        expect(response.body).to include I18n.t('source_label.pmi')
        expect(response.body).to include I18n.t('source_details_label.pro')
      end

      it "sets session[:registration_origin]" do
        expect(session[:registration_origin]).to eq 3
      end

      it "affiche le bloc de confirmation par email, case décochée et champ visible" do
        page = Capybara.string(response.body)

        expect(response.body).to include I18n.t('registration_confirmation_email.email_label')
        expect(page.find("#want_registration_confirmation_email")).not_to be_checked
        expect(page.find("#registration_confirmation_email_field")[:style].to_s).not_to include("display:none")
      end
    end

    context "when URL is inscriptioncaf (non-pro form)" do
      before { get "/inscriptioncaf" }

      it "does not render the registration confirmation email block" do
        expect(response.body).not_to include 'id="want_registration_confirmation_email"'
      end
    end

    context "when URL is inscriptioncaf" do
      it "mentionne la CAF sans utm Programme Malin" do
        get "/inscriptioncaf", params: { utm_caf: 'caf93' }

        expect(response.body).to include I18n.t('inscription_banner.form2')
        expect(response.body).to include 'La CAF'
        expect(response.body).not_to include 'Programme Malin'
      end

      it "remplace la CAF par le Programme Malin avec le lien du Programme Malin" do
        get "/inscriptioncaf", params: { utm_source: 'malin92', utm_caf: 'malin92' }

        expect(response.body).to include I18n.t('inscription_banner.form2_programme_malin')
        expect(response.body).not_to include I18n.t('inscription_banner.form2')
        expect(response.body).not_to include 'La CAF'
      end
    end
  end

  describe "#create" do
    # Faker::Address.postcode tire parfois un code 97xxx (outre-mer), que
    # Child::CreateService#overseas_child_validation refuse : l'inscription
    # échouait alors selon la seed rspec. On fixe un code de métropole.
    let(:parent_postal_code) { '75001' }

    context "when params are valid" do
      let(:birthdate) { Faker::Date.birthday(min_age: 1, max_age: 2) }
      let(:source) { FactoryBot.create(:source) }
      let(:params) {
        {
          child: {
            parent1_attributes: {
              terms_accepted_at: Time.zone.now,
              first_name: Faker::Name.first_name,
              last_name: Faker::Name.last_name,
              phone_number: "066#{Faker::Number.number(digits: 7)}",
              letterbox_name: Faker::Name.name,
              address: Faker::Address.street_address,
              postal_code: parent_postal_code,
              city_name: Faker::Address.city,
              gender: 'f'
            },
            gender: "",
            first_name: Faker::Name.first_name,
            last_name: Faker::Name.last_name,
            "birthdate(3i)" => birthdate.day.to_s,
            "birthdate(2i)" => birthdate.month.to_s,
            "birthdate(1i)" => birthdate.year.to_s,
            tag_list: "",
            child_support_attributes: { important_information: "" },
            parent2_attributes: {
              first_name: "",
              last_name: "",
              phone_number: ""
            },
            children_source_attributes: {
              source_id: source.id,
              details: "",
              registration_department: source.department
            }
          }
        }
      }

      before do
        allow_any_instance_of(SpotHit::SendSmsService).to receive(:call).and_return(SpotHit::SendSmsService.new(nil, nil, nil))
        post "/inscriptioncaf", params: params
      end

      it "redirects to created page with right sms_url_form" do
        expect(response).to redirect_to(created_child_path(sms_url_form: Rails.application.routes.url_helpers.initial_typeform_url(st: Child.last.parent1.security_token), children_under_four_months: Child.duration_in_months(birthdate) < 4, youngest_child_under_twenty_four_months: Child.duration_in_months(birthdate) >= 4 && Child.duration_in_months(birthdate) < 24))
      end
    end

    context "when registering through the PMI channel with a professional email" do
      let(:birthdate) { Faker::Date.birthday(min_age: 1, max_age: 2) }
      let(:source) { FactoryBot.create(:source, channel: 'pmi', department: 75) }
      let(:params) {
        {
          child: {
            parent1_attributes: {
              terms_accepted_at: Time.zone.now,
              first_name: Faker::Name.first_name,
              last_name: Faker::Name.last_name,
              phone_number: "066#{Faker::Number.number(digits: 7)}",
              book_delivery_location: 'pmi',
              book_delivery_organisation_name: 'PMI Henri Barbusse',
              address: Faker::Address.street_address,
              postal_code: parent_postal_code,
              city_name: Faker::Address.city,
              gender: 'f'
            },
            gender: "",
            first_name: Faker::Name.first_name,
            last_name: Faker::Name.last_name,
            "birthdate(3i)" => birthdate.day.to_s,
            "birthdate(2i)" => birthdate.month.to_s,
            "birthdate(1i)" => birthdate.year.to_s,
            tag_list: "",
            child_support_attributes: { important_information: "" },
            parent2_attributes: {
              first_name: "",
              last_name: "",
              phone_number: ""
            },
            children_source_attributes: {
              source_id: source.id,
              details: "",
              registration_department: source.department
            }
          },
          want_registration_confirmation_email: "1",
          registration_confirmation_email: "professionnel@pmi75.fr"
        }
      }

      before do
        allow_any_instance_of(SpotHit::SendSmsService).to receive(:call).and_return(SpotHit::SendSmsService.new(nil, nil, nil))
        post "/inscription3", params: params
      end

      it "saves the professional email on the child's children_source" do
        expect(Child.last.children_source_professional_email).to eq "professionnel@pmi75.fr"
      end
    end

    context "avec le formulaire public d'inscription" do
      let(:details) { 'Instagram' }
      let(:birthdate) { Faker::Date.birthday(min_age: 1, max_age: 2) }
      let(:source) { FactoryBot.create(:source, channel: 'pmi', department: 75) }
      let(:params) {
        {
          child: {
            parent1_attributes: {
              terms_accepted_at: Time.zone.now,
              first_name: 'Mariama',
              last_name: 'Diallo',
              phone_number: "066802#{Faker::Number.number(digits: 4)}",
              book_delivery_location: 'pmi',
              book_delivery_organisation_name: 'PMI Henri Barbusse',
              address: Faker::Address.street_address,
              postal_code: parent_postal_code,
              city_name: Faker::Address.city,
              gender: 'f'
            },
            gender: "",
            first_name: 'Aminata',
            last_name: 'Diallo',
            "birthdate(3i)" => birthdate.day.to_s,
            "birthdate(2i)" => birthdate.month.to_s,
            "birthdate(1i)" => birthdate.year.to_s,
            tag_list: "",
            child_support_attributes: { important_information: "" },
            parent2_attributes: { first_name: "", last_name: "", phone_number: "" },
            children_source_attributes: { source_id: source.id, details: details, registration_department: source.department }
          }
        }
      }

      before do
        allow_any_instance_of(SpotHit::SendSmsService).to receive(:call).and_return(SpotHit::SendSmsService.new(nil, nil, nil))
      end

      it "conserve le détail de source saisi par la famille" do
        post "/inscription3", params: params

        expect(Child.find_by(first_name: 'Aminata').children_source_details).to eq('Instagram')
      end

      context "quand le détail est vide" do
        let(:details) { '' }

        it "ne pose pas « Ajouté par accompagnante »" do
          post "/inscription3", params: params

          expect(Child.find_by(first_name: 'Aminata').children_source_details).to be_blank
        end

        it "ne le pose pas non plus si un AdminUser est connecté dans le navigateur" do
          sign_in FactoryBot.create(:admin_user, user_role: 'caller')

          post "/inscription3", params: params

          expect(Child.find_by(first_name: 'Aminata').children_source_details).to be_blank
        end
      end
    end

    context "when there are errors" do
      let(:birthdate) { Faker::Date.between(from: Child.min_birthdate.tomorrow, to: Child.max_birthdate.yesterday) }
      let(:source) { FactoryBot.create(:source) }
      let(:params) {
        {
          child: {
            parent1_attributes: {
              terms_accepted_at: Time.zone.now,
              first_name: nil,
              last_name: nil,
              phone_number: Faker::PhoneNumber.phone_number,
              letterbox_name: Faker::Name.name,
              address: Faker::Address.street_address,
              postal_code: parent_postal_code,
              city_name: Faker::Address.city
            },
            gender: "",
            first_name: Faker::Name.first_name,
            last_name: Faker::Name.last_name,
            "birthdate(3i)" => birthdate.day.to_s,
            "birthdate(2i)" => birthdate.month.to_s,
            "birthdate(1i)" => birthdate.year.to_s,
            tag_list: "",
            child_support_attributes: { important_information: "" },
            parent2_attributes: {
              first_name: "",
              last_name: "",
              phone_number: ""
            },
            children_source_attributes: {
              source_id: source.id,
              details: "",
              registration_department: source.department
            }
          }
        }
      }

      before { post "/inscription", params: params }

      it "renders forms" do
        expect(response).to render_template(:new)
      end
    end

  end

  describe "#created" do
    it "renders created template" do
      get "/inscrit"
      expect(response).to render_template(:created)
    end

    context "when session[:registration_origin] is not set" do
      before { get "/inscrit" }

      it "renders specific wording" do
        expect(response.body).to include I18n.t('inscription_success.with_widget')
      end
    end

    context "when session[:registration_origin] = 1" do
      before do
        ApplicationController.any_instance.stub(:session).and_return({ registration_origin: 1 })
        get "/inscrit"
      end

      it "renders widget" do
        expect(response.body).to include I18n.t('inscription_success.with_widget')
      end
    end

    context "when session[:registration_origin] = 2" do
      before do
        ApplicationController.any_instance.stub(:session).and_return({ registration_origin: 2 })
        get "/inscrit", params: { sms_url_form: nil }
      end

      it "renders specific wording" do
        expect(response.body).to include 'Si vous avez encore 5 minutes'
      end

      it "does not render widget" do
        expect(response.body).not_to include I18n.t('inscription_success.with_widget')
      end
    end

    context "when session[:registration_origin] = 3" do
      before do
        ApplicationController.any_instance.stub(:session).and_return({ registration_origin: 3 })
        get "/inscrit", params: { sms_url_form: nil }
      end
      it "renders specific wording" do
        expect(response.body).to include I18n.t('inscription_success.pro')
      end

      it "does not render widget" do
        expect(response.body).not_to include I18n.t('inscription_success.with_widget')
      end
    end
  end
end
