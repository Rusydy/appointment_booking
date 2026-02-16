FactoryBot.define do
  factory :user do
    sequence(:name) { |n| "User #{n}" }
    sequence(:email) { |n| "user#{n}@example.com" }
    role { "patient" }

    trait :doctor do
      role { "doctor" }
      sequence(:name) { |n| "Dr. #{Faker::Name.last_name}" }
      sequence(:email) { |n| "doctor#{n}@example.com" }
    end

    trait :patient do
      role { "patient" }
      sequence(:name) { |n| Faker::Name.name }
      sequence(:email) { |n| "patient#{n}@example.com" }
    end

    trait :admin do
      role { "admin" }
      sequence(:name) { |n| "Admin #{n}" }
      sequence(:email) { |n| "admin#{n}@example.com" }
    end
  end
end
