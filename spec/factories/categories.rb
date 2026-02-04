FactoryBot.define do
  factory :category do
    user { nil }
    name { "MyString" }
    color { "MyString" }
    icon { "MyString" }
    is_system { false }
  end
end
