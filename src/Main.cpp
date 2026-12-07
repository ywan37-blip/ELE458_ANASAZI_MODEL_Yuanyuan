#include <boost/mpi.hpp>
#include "repast_hpc/RepastProcess.h"

#include "Model.h"
#include "Location.h"
#include "Household.h"
#include <iomanip>
#include <iostream>
#include <boost/filesystem.hpp>              // making folders, copying model.props
#include <boost/serialization/string.hpp>    // sending the folder name between processes
#include <boost/serialization/vector.hpp>    // collecting each seed's run time
#include "repast_hpc/Properties.h"           // reading the seed range from model.props
#include "repast_hpc/Utilities.h"            // strToInt
#include <fstream>                           // writing run_info.txt and the logs
#include <ctime>                             // the date in the folder name

// gets time helper2026-12-06_14-30-05"
static std::string now(const char* format)
{
	char buf[64];
	std::time_t t = std::time(nullptr);
	std::strftime(buf, sizeof(buf), format, std::localtime(&t));
	return buf;
}

int main(int argc, char** argv){


	std::string configFile = argv[1]; // The name of the configuration file
	std::string propsFile  = argv[2]; // The name of the properties file
	boost::mpi::environment env(argc, argv);
	
	boost::mpi::communicator world; // all the processes started by mpirun
	int rank = world.rank(); // this process's number: 0, 1, 2 ...
	bool batch = world.size() > 1; // started with mpirun -np 2 or more = batch

	// give each process its own private communicator, so each runs a separate model
	MPI_Comm rawSelf;
	MPI_Comm_split(MPI_COMM_WORLD, rank, 0, &rawSelf);
	boost::mpi::communicator self(rawSelf, boost::mpi::comm_take_ownership);

	repast::RepastProcess::init(configFile, &self);  // Repast uses the private one

	std::vector<char*> args(argv, argv + argc); // copy of the command-line settings
	std::string runName, runDir, seedArg, dirArg;
	int first = 0, last = 0, seed = 0;
	double seconds = -1;

	if (batch)
	{
		// seed range and name from model.props (or the command line)
		repast::Properties props(propsFile, argc, argv, &self);
		first = props.contains("random.seed.start") ? repast::strToInt(props.getProperty("random.seed.start")) : 1;
		last  = props.contains("random.seed.end")   ? repast::strToInt(props.getProperty("random.seed.end"))   : first;
		std::string name = props.contains("run.name") ? props.getProperty("run.name") : "run";

		// need one process per seed
		if (world.size() < last - first + 1)
		{
			if (rank == 0)
				std::cerr << "Need " << last - first + 1 << " processes: mpirun --oversubscribe -np "
				          << last - first + 1 << " ./bin/main.exe ..." << std::endl;
			repast::RepastProcess::instance()->done();
			return 1;
		}

		// process 0 makes the dated folder, copies model.props, starts run_info.txt
		if (rank == 0)
		{
			runName = now("%Y-%m-%d_%H-%M-%S") + "_" + name + "_seeds" + std::to_string(first) + "-" + std::to_string(last);
			runDir  = "results/" + runName;
			boost::filesystem::create_directories(runDir);
			boost::filesystem::copy_file(propsFile, runDir + "/model.props");

			std::ofstream info(runDir + "/run_info.txt");
			info << "run:        " << runName << "\n"
			     << "date:       " << now("%Y-%m-%d %H:%M:%S") << "\n"
			     << "seeds:      " << first << " - " << last << "\n"
			     << "name:       " << name << "\n"
			     << "settings:  ";
			for (int i = 3; i < argc; i++) info << " " << argv[i];
			info << "\noutput folders:\n";
			for (int s = first; s <= last; s++) info << "  seed_" << s << "\n";
		}
		boost::mpi::broadcast(world, runDir, 0); // every process learns the folder name

		// this process's seed and its folder, added as if typed after model.props
		seed = first + rank;
		std::string seedDir = runDir + "/seed_" + std::to_string(seed);
		boost::filesystem::create_directories(seedDir);
		seedArg = "random.seed=" + std::to_string(seed);
		dirArg  = "output.dir=" + seedDir;
		args.push_back(&seedArg[0]);
		args.push_back(&dirArg[0]);
	}

	// run the model
	if (!batch || seed <= last)
	{
		double t0 = MPI_Wtime(); // start the clock
		AnasaziModel* model = new AnasaziModel(propsFile, (int)args.size(), args.data(), &self);
		repast::ScheduleRunner& runner = repast::RepastProcess::instance()->getScheduleRunner();
		model->initAgents(); 
		model->initSchedule(runner); 
		runner.run(); 
		delete model; 
		seconds = MPI_Wtime() - t0; 
		if (batch) std::cerr << "seed_" << seed << " finished in " << seconds << " s" << std::endl;
	}

		if (batch)
	{
		std::vector<double> times;
		boost::mpi::gather(world, seconds, times, 0);// every process reports its time to process 0
		if (rank == 0)
		{
			std::cerr << "Starting seeds " << first << "-" << last << " (" << last - first + 1
			          << " in parallel) -> " << runDir << std::endl;
			std::ofstream info(runDir + "/run_info.txt", std::ios::app);
			info << "status:\n";
			for (int s = first; s <= last; s++)
				info << "  seed_" << s << " finished in " << times[s - first] << " s\n";
			info << "finished:   " << now("%Y-%m-%d %H:%M:%S") << "\n";

			boost::filesystem::remove("results/latest"); // point results/latest
			boost::filesystem::create_directory_symlink(runName, "results/latest"); // at this batch
			std::cerr << "Done - results in " << runDir << std::endl;
		}
	}
	repast::RepastProcess::instance()->done();
}
