FactoryBot.define do
  factory :budget do
    user { nil }
    category { nil }
    amount { "9.99" }
    period_type { "MyString" }
    start_date { "2026-02-04" }
    end_date { "2026-02-04" }
    is_active { false }
  end
end
