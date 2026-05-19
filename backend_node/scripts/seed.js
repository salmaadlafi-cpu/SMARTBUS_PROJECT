const { initDatabase, sequelize } = require('../config/database');
const { seedDatabase } = require('../seed');

async function main() {
  await initDatabase();
  await seedDatabase();
  console.log('SmartBus database seeded.');
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await sequelize.close();
  });
