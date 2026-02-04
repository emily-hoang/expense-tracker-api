class CreateCategories < ActiveRecord::Migration[8.1]
  def change
    create_table :categories do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name
      t.string :color
      t.string :icon
      t.boolean :is_system

      t.timestamps
    end
  end
end
