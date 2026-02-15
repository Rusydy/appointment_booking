FactoryBot.define do
  factory :appointment do
    doctor_id { 1 }
    patient_id { 2 }
    start_time { 1.day.from_now }
    end_time { 1.day.from_now + 1.hour }
  end
end
