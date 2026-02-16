FactoryBot.define do
  factory :appointment do
    association :doctor, factory: [:user, :doctor]
    association :patient, factory: [:user, :patient]
    start_time { 1.day.from_now.change(hour: 9, min: 0) }
    end_time { 1.day.from_now.change(hour: 10, min: 0) }

    trait :today do
      start_time { Time.current.change(hour: 14, min: 0) }
      end_time { Time.current.change(hour: 15, min: 0) }
    end

    trait :past do
      start_time { 1.week.ago.change(hour: 9, min: 0) }
      end_time { 1.week.ago.change(hour: 10, min: 0) }
    end

    trait :upcoming do
      start_time { 2.days.from_now.change(hour: 9, min: 0) }
      end_time { 2.days.from_now.change(hour: 10, min: 0) }
    end
  end
end
