const { sequelize } = require('../config/database');

const User = require('./user')(sequelize);
const Bus = require('./bus')(sequelize);
const BusStop = require('./bus_stop')(sequelize);
const EtaInfo = require('./eta_info')(sequelize);
const Report = require('./report')(sequelize);
const Subscription = require('./subscription')(sequelize);
const LineReliability = require('./line_reliability')(sequelize);
const UserScore = require('./user_score')(sequelize);

Bus.hasMany(EtaInfo, { foreignKey: 'busId' });
BusStop.hasMany(EtaInfo, { foreignKey: 'stopId' });
EtaInfo.belongsTo(Bus, { foreignKey: 'busId' });
EtaInfo.belongsTo(BusStop, { foreignKey: 'stopId' });

module.exports = {
  sequelize,
  User,
  Bus,
  BusStop,
  EtaInfo,
  Report,
  Subscription,
  LineReliability,
  UserScore,
};
