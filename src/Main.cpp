#include <boost/mpi.hpp>
#include "repast_hpc/RepastProcess.h"
#include "repast_hpc/Properties.h"
#include "repast_hpc/Utilities.h"

#include "Model.h"
#include "Location.h"
#include "Household.h"
#include <iomanip>
#include <iostream>
#include <string>

int main(int argc, char** argv){
	if (argc < 3) {
		std::cerr << "Usage: " << argv[0] << " <config.props> <model.props>" << std::endl;
		return 1;
	}

	std::string configFile = argv[1]; // The name of the configuration file
	std::string propsFile  = argv[2]; // The name of the properties file

	boost::mpi::environment env(argc, argv);
	boost::mpi::communicator world;

	int worldRank = world.rank();
	int worldSize = world.size();

	// Split MPI_COMM_WORLD into isolated single-rank communicators for parallel independent runs
	MPI_Comm rawSelfComm;
	MPI_Comm_split(MPI_COMM_WORLD, worldRank, 0, &rawSelfComm);
	boost::mpi::communicator selfComm(rawSelfComm, boost::mpi::comm_take_ownership);

	repast::RepastProcess::init(configFile, &selfComm);

	// Read seed range from model.props
	repast::Properties props(propsFile, argc, argv, &selfComm);
	int seedStart = 1;
	int seedEnd = 1;

	if (props.contains("random.seed.start") && props.contains("random.seed.end")) {
		seedStart = repast::strToInt(props.getProperty("random.seed.start"));
		seedEnd = repast::strToInt(props.getProperty("random.seed.end"));
	} else if (props.contains("random.seed")) {
		seedStart = repast::strToInt(props.getProperty("random.seed"));
		seedEnd = seedStart;
	}

	// Round-robin parallel execution across MPI ranks
	for (int s = seedStart + worldRank; s <= seedEnd; s += worldSize) {
		std::string seedOutDir = "outputs/seed_" + std::to_string(s);
		std::cout << "[Rank " << worldRank << "] Running seed " << s
				  << " -> " << seedOutDir << "/NumberOfHousehold.csv" << std::endl;

		AnasaziModel* model = new AnasaziModel(propsFile, argc, argv, &selfComm, s, seedOutDir);
		repast::ScheduleRunner& runner = repast::RepastProcess::instance()->getScheduleRunner();

		model->initAgents();
		model->initSchedule(runner);

		runner.run();
		delete model;
	}

	repast::RepastProcess::instance()->done();
	return 0;
}