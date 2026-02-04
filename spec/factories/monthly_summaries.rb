FactoryBot.define do
  factory :monthly_summary do
    user { nil }
    category { nil }
    year { 1 }
    month { 1 }
    total_amount { "9.99" }
    expense_count { 1 }
    budget_amount { "9.99" }
  end
end
