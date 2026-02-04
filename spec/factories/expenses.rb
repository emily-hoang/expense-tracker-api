FactoryBot.define do
  factory :expense do
    user { nil }
    category { nil }
    amount { "9.99" }
    description { "MyText" }
    expense_date { "2026-02-04" }
    payment_method { "MyString" }
    notes { "MyText" }
  end
end
