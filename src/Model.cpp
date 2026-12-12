#include <stdio.h>
#include <vector>
#include <boost/mpi.hpp>
#include <boost/filesystem.hpp>
#include "repast_hpc/AgentId.h"
#include "repast_hpc/RepastProcess.h"
#include "repast_hpc/Utilities.h"
#include "repast_hpc/Properties.h"
#include "repast_hpc/initialize_random.h"
#include "repast_hpc/SVDataSetBuilder.h"
#include "repast_hpc/Point.h"
#include "repast_hpc/Random.h"
#include "repast_hpc/Schedule.h"
#include "repast_hpc/SharedContext.h"
#include "repast_hpc/SharedDiscreteSpace.h"
#include "repast_hpc/GridComponents.h"
#include <string>
#include <fstream>
#include <stdlib.h>
#include "repast_hpc/Moore2DGridQuery.h"

#include <sstream>
#include <stdexcept>
#include <iomanip>

#include <sys/stat.h>
#include <algorithm>
#include <iostream>

#include "Model.h"

// substracts b<T> to a<T>
template <typename T>
void substract_vector(std::vector<T>& a, const std::vector<T>& b)
{
	typename std::vector<T>::iterator       it = a.begin();
	typename std::vector<T>::const_iterator it2 = b.begin();

	while (it != a.end())
	{
		while (it2 != b.end() && it != a.end())
		{
			if (*it == *it2)
			{
				it = a.erase(it);
				it2 = b.begin();
			}

			else
				++it2;
		}
		if (it != a.end())
			++it;

		it2 = b.begin();
	}
}

AnasaziModel::AnasaziModel(std::string propsFile, int argc, char** argv, boost::mpi::communicator* comm): context(comm) , locationContext(comm)
{
	props = new repast::Properties(propsFile, argc, argv, comm);
	boardSizeX = repast::strToInt(props->getProperty("board.size.x"));
	boardSizeY = repast::strToInt(props->getProperty("board.size.y"));

	testMode = props->contains("test.mode") ? repast::strToInt(props->getProperty("test.mode")) : 0;
	winX = testMode ? repast::strToInt(props->getProperty("test.window.x")) : 0;
	winY = testMode ? repast::strToInt(props->getProperty("test.window.y")) : 0;
	winW = testMode ? repast::strToInt(props->getProperty("test.window.width")) : boardSizeX;
	winH = testMode ? repast::strToInt(props->getProperty("test.window.height")) : boardSizeY;

	testFixedHarvest = props->contains("test.fixed.harvest") ? repast::strToDouble(props->getProperty("test.fixed.harvest")) : 0.0;
	testFixedSoil    = props->contains("test.fixed.soil")    ? repast::strToDouble(props->getProperty("test.fixed.soil"))    : 0.0;
	if (props->contains("test.fixed.harvest.on")) testFixedHarvestOn = (props->getProperty("test.fixed.harvest.on") == "true");
	if (props->contains("test.fixed.soil.on"))    testFixedSoilOn    = (props->getProperty("test.fixed.soil.on") == "true");

	initializeRandom(*props, comm);
	repast::Point<double> origin(0,0);
	repast::Point<double> extent(boardSizeX, boardSizeY);
	repast::GridDimensions gd (origin, extent);

	int procX = repast::strToInt(props->getProperty("proc.per.x"));
	int procY = repast::strToInt(props->getProperty("proc.per.y"));
	int bufferSize = repast::strToInt(props->getProperty("grid.buffer"));

	std::vector<int> processDims;
	processDims.push_back(procX);
	processDims.push_back(procY);
	householdSpace = new repast::SharedDiscreteSpace<Household, repast::StrictBorders, repast::SimpleAdder<Household> >("AgentDiscreteSpace",gd,processDims,bufferSize, comm);
	locationSpace = new repast::SharedDiscreteSpace<Location, repast::StrictBorders, repast::SimpleAdder<Location> >("LocationDiscreteSpace",gd,processDims,bufferSize, comm);

	context.addProjection(householdSpace);
	locationContext.addProjection(locationSpace);

	param.startYear = repast::strToInt(props->getProperty("start.year"));
	param.endYear = repast::strToInt(props->getProperty("end.year"));
	param.maxStorageYear = repast::strToInt(props->getProperty("max.store.year"));
	param.maxStorage = repast::strToInt(props->getProperty("max.storage"));
	param.householdNeed = repast::strToInt(props->getProperty("household.need"));
	param.minFissionAge = repast::strToInt(props->getProperty("min.fission.age"));
	param.maxFissionAge = repast::strToInt(props->getProperty("max.fission.age"));
	param.minDeathAge = repast::strToInt(props->getProperty("min.death.age"));
	param.maxDeathAge = repast::strToInt(props->getProperty("max.death.age"));
	param.maxDistance = repast::strToInt(props->getProperty("max.distance"));
	param.initMinCorn = repast::strToInt(props->getProperty("initial.min.corn"));
	param.initMaxCorn = repast::strToInt(props->getProperty("initial.max.corn"));

	param.annualVariance = repast::strToDouble(props->getProperty("annual.variance"));
	param.spatialVariance = repast::strToDouble(props->getProperty("spatial.variance"));
	param.fertilityProbability = repast::strToDouble(props->getProperty("fertility.prop"));
	param.harvestAdjustment = repast::strToDouble(props->getProperty("harvest.adj"));
	param.maizeStorageRatio = repast::strToDouble(props->getProperty("new.household.ini.maize"));

    if (props->contains("soil.degradation"))
    {
    param.soilDegradation = repast::strToDouble(
        props->getProperty("soil.degradation"));
    }
    else
    {
    param.soilDegradation = 0.02;
    }

    if (props->contains("soil.recovery"))
    {
    param.soilRecovery = repast::strToDouble(
        props->getProperty("soil.recovery"));
    }
    else
    {
    param.soilRecovery = 0.01;
    }

    if (props->contains("soil.min.quality"))
    {
    param.soilMinQuality = repast::strToDouble(
        props->getProperty("soil.min.quality"));
    }
    else
{
    param.soilMinQuality = 0.50;
}

	year = param.startYear;
	stopAt = param.endYear - param.startYear + 1;
	fissionGen = new repast::DoubleUniformGenerator(repast::Random::instance()->createUniDoubleGenerator(0,1));
	deathAgeGen = new repast::IntUniformGenerator(repast::Random::instance()->createUniIntGenerator(param.minDeathAge,param.maxDeathAge));
	yieldGen = new repast::NormalGenerator(repast::Random::instance()->createNormalGenerator(0,param.annualVariance));
	soilGen = new repast::NormalGenerator(repast::Random::instance()->createNormalGenerator(0,param.spatialVariance));
	initAgeGen = new repast::IntUniformGenerator(repast::Random::instance()->createUniIntGenerator(0,param.minDeathAge));
	initMaizeGen = new repast::IntUniformGenerator(repast::Random::instance()->createUniIntGenerator(param.initMinCorn,param.initMaxCorn));

	//should we do the additional outputs
	viewerOutput = (props->getProperty("viewer.output") == "true");
	useTrustNetwork        = (props->getProperty("feature.trust.network") == "true");
	useReactiveEnvironment = (props->getProperty("feature.reactive.environment") == "true");
	useSoilFertility       = (props->getProperty("feature.soil.fertility") == "true");

	//get the outputs dir from properties

	outputdir=props->getProperty("output.dir");

	
	if (outputdir.empty()){
		outputdir="outputs";
	}

	boost::filesystem::create_directories(outputdir);
	std::cout << "outputdir='" << outputdir << "' viewerOutput=" << viewerOutput << std::endl;
	std::cout << "Features: trust=" << useTrustNetwork << " reactive=" << useReactiveEnvironment << " soil=" << useSoilFertility << std::endl;

	if (useTrustNetwork)
	{
		TrustParams tp;
		tp.tKin      = props->contains("trust.kin")       ? repast::strToDouble(props->getProperty("trust.kin"))       : 0.8;
		tp.t0        = props->contains("trust.neighbour") ? repast::strToDouble(props->getProperty("trust.neighbour")) : 0.4;
		tp.threshold = props->contains("trust.threshold") ? repast::strToDouble(props->getProperty("trust.threshold")) : 0.2;
		tp.theta     = props->contains("trust.theta")     ? repast::strToDouble(props->getProperty("trust.theta"))     : 0.5;
		tp.mu        = props->contains("trust.mu")        ? repast::strToDouble(props->getProperty("trust.mu"))        : 1.0;
		tp.eta       = props->contains("trust.eta")       ? repast::strToDouble(props->getProperty("trust.eta"))       : 0.1;
		tp.delta     = props->contains("trust.delta")     ? repast::strToDouble(props->getProperty("trust.delta"))     : 0.2;
		tp.kappa     = props->contains("trust.kappa")     ? repast::strToDouble(props->getProperty("trust.kappa"))     : 0.05;
		tp.radius    = props->contains("trust.radius")    ? repast::strToInt(props->getProperty("trust.radius"))       : 5;
		tp.need = param.householdNeed;
		tp.maxStorage = param.maxStorage;
		trustNet = new TrustNetwork(tp, outputdir);
	}

	string resultFile = props->getProperty("result.file");

	houseNumout.open(outputdir+"/"+resultFile);
	houseNumout << "Year,Number-of-Households" << endl;

	// Load historical population data
	readHistoricalPopulation();
	populationErrorOut.open(outputdir + "/PopulationError.csv");

if (!populationErrorOut.is_open())
{
    throw std::runtime_error(
        "Unable to open PopulationError.csv"
    );
}

populationErrorOut
    << "Year,Historical,Simulated,SquaredError\n";


	if (viewerOutput)
{



	envOut.open(outputdir + "/environment.csv");
	envOut << "year,streams,alluvium,pdsi_general,pdsi_north,pdsi_mid,pdsi_natural,pdsi_upland,pdsi_kinbiko" << endl;


	cellOut.open(outputdir + "/cell_years.csv");
	cellOut << "year,x,y,yield,water,state,soil_quality"<< endl;

	householdOut.open(outputdir + "/household.csv");
	householdOut << "year,id,house_x,house_y,field_x,field_y,maize,age"<< endl;
}

}

AnasaziModel::~AnasaziModel()
{
	delete props;
	delete trustNet;
	houseNumout.close();
	populationErrorOut.close();
	if (reactiveOut.is_open()) reactiveOut.close();
	if (viewerOutput)
{
	envOut.close();
	cellOut.close();
	householdOut.close();
}
}

void AnasaziModel::initAgents()
{
	int rank = repast::RepastProcess::instance()->rank();

	if (testMode != 0 &&
	    (winX < 0 || winY < 0 || winW < 1 || winH < 1 ||
	     winX + winW > boardSizeX || winY + winH > boardSizeY))
	{
		std::cerr << "test.window.* is outside the board" << std::endl;
		exit(1);
	}

	double vegStart = props->contains("veg.start") ? repast::strToDouble(props->getProperty("veg.start")) : 1.0;

	int LocationID = 0;
	for(int i=0; i<boardSizeX; i++ )
	{
		for(int j=0; j<boardSizeY; j++)
		{
			repast::AgentId id(LocationID, rank, 1);
			double soil = soilGen->next();   // always draw, so the random stream stays aligned
			if (testMode != 0 && testFixedSoilOn && testFixedSoil > 0 && inWindow(i, j)) soil = testFixedSoil;
			Location* agent = new Location(id, soil, vegStart);
			locationContext.addAgent(agent);
			locationSpace->moveTo(id, repast::Point<int>(i, j));
			LocationID++;
		}
	}

	readCsvMap();
	readCsvWater();
	readCsvPdsi();
	readCsvHydro();

	setupEnvironment();

	if (testMode != 0)
	{
	for (int i = winX; i < winX + winW; i++)
		for (int j = winY; j < winY + winH; j++)
			windowCells.insert(locationSpace->getObjectAt(repast::Point<int>(i, j)));
	}


	if (viewerOutput)
	{
		std::ofstream cellsOut(outputdir + "/cells.csv");
		cellsOut << "x,y,zone,maize_zone,soil_quality" << endl;

		for (int i = 0; i < boardSizeX; i++)
		{
			for (int j = 0; j < boardSizeY; j++)
			{
				std::vector<Location*> locationList;
				locationSpace->getObjectsAt(repast::Point<int>(i, j), locationList);
				Location* loc = locationList[0];

				cellsOut << i << "," << j << ","
				         << loc->getZone() << ","
				         << loc->getMaizeZone() << ","
				         << loc->getSoilQuality()
				         << "\n";
			}
		}
		cellsOut.close();

	}




	int noOfAgents  = repast::strToInt(props->getProperty("count.of.agents"));
	if (testMode == 1) noOfAgents = 0;
	if (testMode == 2) {
		noOfAgents = props->contains("test.households") ? repast::strToInt(props->getProperty("test.households")) : 1;
		enableFission = true;  // Change to true when you want fission enabled
	}
	int xMin = 0, xMax = boardSizeX - 1, yMin = 0, yMax = boardSizeY - 1;
	if (testMode != 0)
	{
		xMin = winX; xMax = winX + winW - 1;
		yMin = winY; yMax = winY + winH - 1;
	}
	repast::IntUniformGenerator xGen = repast::IntUniformGenerator(repast::Random::instance()->createUniIntGenerator(xMin, xMax));
	repast::IntUniformGenerator yGen = repast::IntUniformGenerator(repast::Random::instance()->createUniIntGenerator(yMin, yMax));
		for(int i=0; i<noOfAgents; i++)
	{
		repast::AgentId id(houseID, rank, 2);
		int initAge = initAgeGen->next();
		int mStorage = initMaizeGen->next();
		Household* agent = new Household(id, initAge, deathAgeGen->next(), mStorage);
		context.addAgent(agent);

		bool houseNotFound = true;
		do {
			int x = xGen.next();
			int y = yGen.next();
			repast::Point<int> locationRepast(x,y);
			Location* randomLocation = locationSpace->getObjectAt(locationRepast);
			if(randomLocation->getState() != 2) {  // as long is not a field (it could be empty or the residence of another household)
				householdSpace->moveTo(id, locationRepast);
				randomLocation->setState(1);
				houseNotFound = false;
			}
		} while(houseNotFound);

		houseID++;
	}

	updateLocationProperties();

	if (testMode != 0)
	{
		double best = 0;
		int ok = 0;
		for (std::unordered_set<Location*>::const_iterator it = windowCells.begin(); it != windowCells.end(); ++it)
		{
			double e = (double)(*it)->getExpectedYield();
			if (e > best) best = e;
			if (e >= param.householdNeed) ok++;
		}
		std::cout << "TEST MODE " << testMode << " window (" << winX << "," << winY << ") "
	        	  << winW << "x" << winH << " cells " << windowCells.size()
	        	  << " fixedHarvest " << testFixedHarvest << " fixedSoil " << testFixedSoil
	        	  << " best " << best << " meetingNeed " << ok << std::endl;
	}

	{
		std::ofstream good(outputdir + "/good_cells.csv");
		for (int i = 0; i < boardSizeX; i++)
			for (int j = 0; j < boardSizeY; j++)
			{
				Location* l = locationSpace->getObjectAt(repast::Point<int>(i, j));
				if ((double)l->getExpectedYield() >= param.householdNeed)
					good << i << "," << j << "," << l->getExpectedYield() << "\n";
			}
		good.close();
	}

	repast::SharedContext<Household>::const_iterator local_agents_iter = context.begin();
	repast::SharedContext<Household>::const_iterator local_agents_end = context.end();

	while(local_agents_iter != local_agents_end)
	{
		Household* household = (&**local_agents_iter);
		if(household->death())
		{
			repast::AgentId id = household->getId();
			local_agents_iter++;

			std::vector<int> houseIntLocation;
			householdSpace->getLocation(id, houseIntLocation);

			std::vector<Location*> locationList;
			if(!houseIntLocation.empty())
			{
				Location* householdLocation = locationSpace->getObjectAt(repast::Point<int>(houseIntLocation));
				householdLocation->setState(0);  // set the household residence to empty
			}
			context.removeAgent(id);
		}
		else
		{
			local_agents_iter++;
			fieldSearch(household);
		}
	}
}

bool AnasaziModel::inWindow(int x, int y) const
{
	return testMode == 0 ||
	       (x >= winX && x < winX + winW && y >= winY && y < winY + winH);
}

bool AnasaziModel::isActive(Location* loc) const
{
	return testMode == 0 || windowCells.count(loc) > 0;
}

void AnasaziModel::doPerTick()
{
	std::cout << "Year " << year << " starting, " << context.size() << " households" << std::endl;
	if (useSoilFertility)       updateSoilFertility();
	updateLocationProperties();
	if (useReactiveEnvironment) updateReactiveEnvironment();
	writeOutputToFile();
	year++;
	if (useTrustNetwork)        updateTrustNetwork();
	updateHouseholdProperties();
}

void AnasaziModel::initSchedule(repast::ScheduleRunner& runner)
{
	runner.scheduleEvent(1, 1, repast::Schedule::FunctorPtr(new repast::MethodFunctor<AnasaziModel> (this, &AnasaziModel::doPerTick)));
	runner.scheduleStop(stopAt);
}


void AnasaziModel::readHistoricalPopulation()
{
    std::ifstream file("data/target_data.csv");

    if (!file.is_open())
    {
        throw std::runtime_error(
            "Unable to open historical population data"
        );
    }

    std::string line;

    while (std::getline(file, line))
    {
        std::istringstream row(line);

        int historicalYear;
        int population;
        char comma;

        if (!(row >> historicalYear >> comma >> population)
            || comma != ',' || population < 0)
        {
            throw std::runtime_error(
                "Invalid historical population data"
            );
        }

        if (!historicalPopulation.emplace(
                historicalYear, population).second)
        {
            throw std::runtime_error(
                "Duplicate historical year"
            );
        }
    }

    if (file.bad() || historicalPopulation.empty())
    {
        throw std::runtime_error(
            "Historical population data is empty or unreadable"
        );
    }
}



void AnasaziModel::readCsvMap()
{
	int x,y,z , mz;
	string zone, maizeZone, temp;

	std::ifstream file ("data/map.csv");//define file object and open map.csv
	file.ignore(500,'\n');//Ignore first line

	while(1)//read until end of file
	{
		getline(file,temp,',');
		if(!temp.empty())
		{
			x = repast::strToInt(temp); //Read until ',' and convert to int & store in x
			getline(file,temp,',');
			y = repast::strToInt(temp); //Read until ',' and convert to int & store in y
			getline(file,temp,','); //colour
			getline(file,zone,',');// read until ',' and store into zone
			getline(file,maizeZone,'\n');// read until next line and store into maizeZone
			if(zone == "\"Empty\"")
			{
				z = 0;
			}
			else if(zone == "\"Natural\"")
			{
				z = 1;
			}
			else if(zone == "\"Kinbiko\"")
			{
				z = 2;
			}
			else if(zone == "\"Uplands\"")
			{
				z = 3;
			}
			else if(zone == "\"North\"")
			{
				z = 4;
			}
			else if(zone == "\"General\"")
			{
				z = 5;
			}
			else if(zone == "\"North Dunes\"")
			{
				z = 6;
			}
			else if(zone == "\"Mid Dunes\"")
			{
				z = 7;
			}
			else if(zone == "\"Mid\"")
			{
				z = 8;
			}
			else
			{
				z = 99;
			}

			if(maizeZone.find("Empty") != std::string::npos)
			{
				mz = 0;
			}
			else if(maizeZone.find("No_Yield") != std::string::npos)
			{
				mz = 1;
			}
			else if(maizeZone.find("Yield_1") != std::string::npos)
			{
				mz = 2;
			}
			else if(maizeZone.find("Yield_2") != std::string::npos)
			{
				mz = 3;
			}
			else if(maizeZone.find("Yield_3") != std::string::npos)
			{
				mz = 4;
			}
			else if(maizeZone.find("Sand_dune") != std::string::npos)
			{
				mz = 5;
			}
			else
			{
				mz = 99;
			}
			std::vector<Location*> locationList;
			locationSpace->getObjectsAt(repast::Point<int>(x, y), locationList);
			locationList[0]->setZones(z,mz);
		}
		else{
			goto endloop;
		}
	}
	endloop: ;
}

void AnasaziModel::readCsvWater()
{
	//read "type","start date","end date","x","y"
	int type, startYear, endYear, x, y;
	string temp;

	std::ifstream file ("data/water.csv");//define file object and open water.csv
	file.ignore(500,'\n');//Ignore first line
	while(1)//read until end of file
	{
		getline(file,temp,',');
		if(!temp.empty())
		{
			getline(file,temp,',');
			getline(file,temp,',');
			getline(file,temp,',');
			type = repast::strToInt(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			startYear = repast::strToInt(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			endYear = repast::strToInt(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			x = repast::strToInt(temp); //Read until ',' and convert to int
			getline(file,temp,'\n');
			y = repast::strToInt(temp); //Read until ',' and convert to int

			std::vector<Location*> locationList;
			locationSpace->getObjectsAt(repast::Point<int>(x, y), locationList);
			locationList[0]->addWaterSource(type,startYear, endYear);
			//locationList[0]->checkWater(existStreams, existAlluvium, x, y, year);
		}
		else
		{
			goto endloop;
		}
	}
	endloop: ;
}

void AnasaziModel::readCsvPdsi()
{
	//read "year","general","north","mid","natural","upland","kinbiko"
	int i=0;
	string temp;

	std::ifstream file ("data/pdsi.csv");//define file object and open pdsi.csv
	file.ignore(500,'\n');//Ignore first line

	while(1)//read until end of file
	{
		getline(file,temp,',');
		if(!temp.empty())
		{
			pdsi[i].year = repast::strToInt(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			pdsi[i].pdsiGeneral = repast::strToDouble(temp); //Read until ',' and convert to double
			getline(file,temp,',');
			pdsi[i].pdsiNorth = repast::strToDouble(temp); //Read until ',' and convert to double
			getline(file,temp,',');
			pdsi[i].pdsiMid = repast::strToDouble(temp); //Read until ',' and convert to double
			getline(file,temp,',');
			pdsi[i].pdsiNatural = repast::strToDouble(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			pdsi[i].pdsiUpland = repast::strToDouble(temp); //Read until ',' and convert to int
			getline(file,temp,'\n');
			pdsi[i].pdsiKinbiko = repast::strToDouble(temp); //Read until ',' and convert to double
			i++;
		}
		else{
			goto endloop;
		}
	}
	endloop: ;
}

void AnasaziModel::readCsvHydro()
{
	//read "year","general","north","mid","natural","upland","kinbiko"
	string temp;
	int i =0;

	std::ifstream file ("data/hydro.csv");//define file object and open hydro.csv
	file.ignore(500,'\n');//Ignore first line

	while(1)//read until end of file
	{
		getline(file,temp,',');
		if(!temp.empty())
		{
			hydro[i].year = repast::strToInt(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			hydro[i].hydroGeneral = repast::strToDouble(temp); //Read until ',' and convert to double
			getline(file,temp,',');
			hydro[i].hydroNorth = repast::strToDouble(temp); //Read until ',' and convert to double
			getline(file,temp,',');
			hydro[i].hydroMid = repast::strToDouble(temp); //Read until ',' and convert to double
			getline(file,temp,',');
			hydro[i].hydroNatural = repast::strToDouble(temp); //Read until ',' and convert to int
			getline(file,temp,',');
			hydro[i].hydroUpland = repast::strToDouble(temp); //Read until ',' and convert to int
			getline(file,temp,'\n');
			hydro[i].hydroKinbiko = repast::strToDouble(temp); //Read until ',' and convert to double
			i++;
		}
		else
		{
			goto endloop;
		}
	}
	endloop: ;
}

int AnasaziModel::yieldFromPdsi(int zone, int maizeZone)
{
	int pdsiValue, row, col;
	switch(zone)
	{
		case 1:
			pdsiValue = pdsi[year-param.startYear].pdsiNatural;
			break;
		case 2:
			pdsiValue = pdsi[year-param.startYear].pdsiKinbiko;
			break;
		case 3:
			pdsiValue = pdsi[year-param.startYear].pdsiUpland;
			break;
		case 4:
		case 6:
			pdsiValue = pdsi[year-param.startYear].pdsiNorth;
			break;
		case 5:
			pdsiValue = pdsi[year-param.startYear].pdsiGeneral;
			break;
		case 7:
		case 8:
			pdsiValue = pdsi[year-param.startYear].pdsiMid;
			break;
		default:
			return 0;
	}

	/* Rows of pdsi table*/
	if(pdsiValue < -3)
	{
		row = 0;
	}
	else if(pdsiValue >= -3 && pdsiValue < -1)
	{
		row = 1;
	}
	else if(pdsiValue >= -1 && pdsiValue < 1)
	{
		row = 2;
	}
	else if(pdsiValue >= 1 && pdsiValue < 3)
	{
		row = 3;
	}
	else if(pdsiValue >= 3)
	{
		row = 4;
	}
	else
	{
		return 0;
	}

	/* Col of pdsi table*/
	if(maizeZone >= 2)
	{
		col = maizeZone - 2;
	}
	else
	{
		return 0;
	}

	return yieldLevels[row][col];
}

double AnasaziModel::hydroLevel(int zone)
{
	switch(zone)
	{
		case 1:
			return hydro[year-param.startYear].hydroNatural;
		case 2:
			return hydro[year-param.startYear].hydroKinbiko;
		case 3:
			return hydro[year-param.startYear].hydroUpland;
		case 4:
		case 6:
			return hydro[year-param.startYear].hydroNorth;
		case 5:
			return hydro[year-param.startYear].hydroGeneral;
		case 7:
		case 8:
			return hydro[year-param.startYear].hydroMid;
		default:
			return 0;
	}
}

void AnasaziModel::checkWaterConditions()
{
	if ((year >= 280 && year < 360) or (year >= 800 && year < 930) or (year >= 1300 && year < 1450))
	{
		existStreams = true;
	}
	else
	{
		existStreams = false;
	}

	if (((year >= 420) && (year < 560)) or ((year >= 630) && (year < 680)) or	((year >= 980) && (year < 1120)) or ((year >= 1180) && (year < 1230)))
	{
		existAlluvium = true;
	}
	else
	{
		existAlluvium = false;
	}
}


void AnasaziModel::updatePopulationError()
{
    auto it = historicalPopulation.find(year);

    if (it == historicalPopulation.end())
    {
        throw std::runtime_error(
            "Missing historical population for year "
            + std::to_string(year)
        );
    }

    int historical = it->second;
    int simulated = context.size();

    double error =
        static_cast<double>(simulated) - historical;

    double squaredError = error * error;

    sumSquaredError += squaredError;
    mseSampleCount++;

    populationErrorOut << year << ","
                       << historical << ","
                       << simulated << ","
                       << squaredError << "\n";
}


void AnasaziModel::writeMSE()
{
    if (mseSampleCount == 0)
    {
        throw std::runtime_error(
            "Cannot calculate MSE without observations"
        );
    }

    double mse = sumSquaredError / mseSampleCount;

    std::ofstream mseOut(outputdir + "/MSE.csv");

    if (!mseOut.is_open())
    {
        throw std::runtime_error(
            "Unable to open MSE.csv"
        );
    }

    mseOut << "Seed,StartYear,EndYear,Samples,MSE\n";

    mseOut << props->getProperty("random.seed") << ","
           << param.startYear << ","
           << param.endYear << ","
           << mseSampleCount << ","
           << std::setprecision(15) << mse << "\n";

    std::cout << "Population MSE: " << mse << std::endl;
}



void AnasaziModel::writeOutputToFile()
{
	//orginal data
	houseNumout << year << "," <<  context.size() << std::endl;



    // Calculate annual population error
    updatePopulationError();

    // Export final MSE at the end of the simulation
    if (year == param.endYear)
    {
        writeMSE();
    }



	if (viewerOutput) //if value is true
{
	//new stuff added by jack
	writeEnvironment();
	writeCellYears();
	writeHouseHolds();
}
}

void AnasaziModel::writeEnvironment(){

	int i =year - param.startYear;

//write one row for the current year
	envOut << year << ","
		   << existStreams << ","
		   << existAlluvium << ","
		   << pdsi[i].pdsiGeneral << "," 
		   << pdsi[i].pdsiNorth << "," 
		   << pdsi[i].pdsiMid << "," 
		   << pdsi[i].pdsiNatural << "," 
		   << pdsi[i].pdsiUpland << "," 
		   << pdsi[i].pdsiKinbiko << "\n";
}

void AnasaziModel::writeCellYears(){
	//go through x and y
	for (int i = 0;i < boardSizeX; i++){
		for (int j = 0;j < boardSizeY; j++){
			
			//get current location?
			std::vector<Location*> locationList;
			locationSpace->getObjectsAt(repast::Point<int>(i, j), locationList);
			Location* loc = locationList[0];

			//produces maise
			//or produces water 
			
			if ( !( loc -> getMaizeZone() >= 2  ||  loc -> getWater()) ){
				continue;
			}        	
			// yield, water, state 
			cellOut << year << "," << i << "," << j << ","
			<< loc -> getExpectedYield() << ","
			<< loc -> getWater() << ","
		    << loc -> getState() << ","
            << loc -> getSoilQuality()
            << "\n";

		}
	}

}

void AnasaziModel::writeHouseHolds(){
	repast::SharedContext<Household>::const_iterator local_agents_iter  = context.begin();
	repast::SharedContext<Household>::const_iterator local_agents_end = context.end();

	while(local_agents_iter != local_agents_end){
		Household* household = (&**local_agents_iter); 

		//house
		std::vector<int> houseloc;
		householdSpace->getLocation(household->getId(),houseloc);

		//field cell
		int fx =-1;
		int fy =-1;

		Location* field = household->getAssignedField();

		//no feild
		if (field!=NULL)
		{
			std::vector<int> fieldloc;
			locationSpace->getLocation(field->getId(), fieldloc);
			fx = fieldloc[0];
			fy = fieldloc[1];
		}

		//write the row
		householdOut << year << ","
		    << household->getId().id() << ","
		    << houseloc[0] << "," << houseloc[1] << ","
		    << fx << "," << fy << ","
		    << household->getMaizeStorage() << ","
		    << household->getAge()
		    << "\n";

		local_agents_iter++;
	}
}

void  AnasaziModel::updateLocationProperties()
{
	checkWaterConditions();
	int x = 0;
	for(int i=0; i<boardSizeX; i++ )
	{
		for(int j=0; j<boardSizeY; j++)
		{
			std::vector<Location*> locationList;
			locationSpace->getObjectsAt(repast::Point<int>(i, j), locationList);
			locationList[0]->checkWater(existStreams,existAlluvium, i, j, year);
			int mz = locationList[0]->getMaizeZone();
			int z = locationList[0]->getZone();
			int y = yieldFromPdsi(z,mz);
			double noise = yieldGen->next();   // always draw, so the random stream stays aligned
			Location* loc = locationList[0];
			if (testMode != 0 && testFixedHarvestOn && testFixedHarvest > 0 && isActive(loc))
			{
				// fixed climate: same expected harvest every year, still scaled by soil quality
				y = (int)(testFixedHarvest / param.harvestAdjustment + 0.5);
				noise = 0.0;
			}
						loc->calculateYield(y, param.harvestAdjustment, noise);
			if (envParams.level >= 1)                                   // prey exist from level 1 up
			{
				double before = loc->getExpectedYield();
				double lost = loc->cropDamage(envParams.cropDamageRate, envParams.cropDamageMax, envParams.preyCap);
				if (loc->getState() == 2) { cropGrown += before; cropLost += lost; }   // 2 = a farmed field
			}
				}
	}
}

void AnasaziModel::updateHouseholdProperties()
{
	int noOfAgents = context.size();
	if (noOfAgents < 1)
		return;
    std::vector<Household*> agents;
    context.selectAgents(repast::SharedContext<Household>::LOCAL, noOfAgents, agents);
    std::vector<Household*>::iterator it = agents.begin();
    while(it != agents.end()) {
        Household* household;
        household = (*it);
        if(household->death())
        {
            removeHousehold(household);
        }
        else
        {
            if(enableFission && household->fission(param.minFissionAge,param.maxFissionAge, fissionGen->next(), param.fertilityProbability))
            {
                int rank = repast::RepastProcess::instance()->rank();
                repast::AgentId id(houseID, rank, 2);
                int mStorage = household->splitMaizeStored(param.maizeStorageRatio);
                Household* newAgent = new Household(id, 0, deathAgeGen->next(), mStorage);
                context.addAgent(newAgent);
		if (trustNet) trustNet->setParent(newAgent->getId().id(), household->getId().id());

                std::vector<int> loc;
                householdSpace->getLocation(household->getId(), loc);
                householdSpace->moveTo(id, repast::Point<int>(loc[0], loc[1]));
                fieldSearch(newAgent);
                houseID++;
            }

            bool fieldFound = true;
            if(!(household->checkMaize(param.householdNeed)))
            {
                fieldFound = fieldSearch(household);
            }
            if(fieldFound)
            {
                household->nextYear(param.householdNeed);
            }
            
        }
        it++;
    }
}

bool AnasaziModel::fieldSearch(Household* household)
{
	/******** Choose Field ********/
	std::vector<int> houseIntLocation;
	householdSpace->getLocation(household->getId(), houseIntLocation);

	std::vector<Location*> neighbouringLocations;
	std::unordered_set<Location*> checkedLocations;  // perf: O(1) lookup instead of std::find on a vector; same behaviour
	repast::Moore2DGridQuery<Location> moore2DQuery(locationSpace);

	int maxRangeX = std::max(std::abs(houseIntLocation[0] - boardSizeX), houseIntLocation[0]);
	int maxRangeY = std::max(std::abs(houseIntLocation[1] - boardSizeY), houseIntLocation[1]);
	int maxRange = std::max(maxRangeX, maxRangeY);
	if (testMode != 0) maxRange = std::max(winW, winH);

	for(int range=1; range<=maxRange; range++) {
		moore2DQuery.query(houseIntLocation, range, false, neighbouringLocations);
		Location* newLocation = searchNeigbourhoodForField(neighbouringLocations, checkedLocations);

		if(newLocation != nullptr) {
			household->chooseField(newLocation);
			if(range > 10) {
				// Need to relocate household because field is too far away
				bool foundNewHousehold = relocateHousehold(household);
				if(foundNewHousehold) {
					return true;
				} else {
					// No Household residency found, then remove household
					removeHousehold(household);
					return false;
				}
			}
			return true; //field found within 10 cells, nothing more to do
		}
	}
	// Field not found, then remove household
	removeHousehold(household);
	return false;
}

void AnasaziModel::removeHousehold(Household* household)
{
	//std::cout << "REMOVED household, tick "
        //<< repast::RepastProcess::instance()->getScheduleRunner().currentTick()
        //<< ", old age: " << household->death()
        //<< ", had field: " << (household->getAssignedField() != NULL) << std::endl;

	if (trustNet) trustNet->forget(household->getId().id());

	repast::AgentId id = household->getId();

	std::vector<int> houseIntLocation;
	householdSpace->getLocation(id, houseIntLocation);

	std::vector<Household*> householdList;
	if(!houseIntLocation.empty())
	{
		Location* householdLocation = locationSpace->getObjectAt(repast::Point<int>(houseIntLocation));
		householdSpace->getObjectsAt(repast::Point<int>(houseIntLocation), householdList);
		if(householdList.size() == 1)
		{
			householdLocation->setState(0);  // set the state to empty if there is only one household in this location
		}
		if(household->getAssignedField()!= NULL)
		{
			std::vector<int> fieldIntLocation;
			locationSpace->getLocation(household->getAssignedField()->getId(), fieldIntLocation);
			Location* fieldLocation = locationSpace->getObjectAt(repast::Point<int>(fieldIntLocation));
			fieldLocation->setState(0);
		}
	}

	context.removeAgent(id);
}

bool AnasaziModel::relocateHousehold(Household* household)
{
	std::vector<Location*> fieldNeighbouringLocations;
	std::vector<int> fieldIntLocation, houseIntLocation;
	// get the location of the field and household
	locationSpace->getLocation(household->getAssignedField()->getId(), fieldIntLocation);
	householdSpace->getLocation(household->getId(), houseIntLocation);
	int fieldExpectedYield = household->getAssignedField()->getExpectedYield();

	Location* householdLocation = locationSpace->getObjectAt(repast::Point<int>(houseIntLocation));

	int maxRangeX = std::max(std::abs(fieldIntLocation[0] - boardSizeX), fieldIntLocation[0]);
	int maxRangeY = std::max(std::abs(fieldIntLocation[1] - boardSizeY), fieldIntLocation[1]);
	int maxRange = std::max(maxRangeX, maxRangeY);
	if (testMode != 0) maxRange = std::max(winW, winH);

	repast::Moore2DGridQuery<Location> moore2DQuery(locationSpace);
	std::vector<int> futureHouseIntLocation;

	std::unordered_set<Location*> checkedHouseLocations;  // perf: O(1) lookup instead of std::find on a vector; same behaviour

	for(int range=10; range<=maxRange; range++) {
		moore2DQuery.query(fieldIntLocation, range, false, fieldNeighbouringLocations);
		Location* newLocation = searchNeibourhoodforResidence(fieldNeighbouringLocations, checkedHouseLocations, fieldExpectedYield);
		if(newLocation != nullptr) {
			// Set the state of the household's old location to 0 if it is the only household in that location
			std::vector<Household*> householdsCurrentlyLivingInLocation;
			householdSpace->getObjectsAt(repast::Point<int>(houseIntLocation), householdsCurrentlyLivingInLocation);
			if(householdsCurrentlyLivingInLocation.size() == 1) {
				// set the location state to empty if there is only one household living there, which is about to move out
				householdLocation->setState(0);
			}
			locationSpace->getLocation(newLocation->getId(),futureHouseIntLocation);
			householdSpace->moveTo(household->getId(),repast::Point<int>(futureHouseIntLocation));
			newLocation->setState(1);
			return true;
		}
	}
	return false;
}

Location* AnasaziModel::searchNeigbourhoodForField(
	const std::vector<Location*>& neighbouringLocations, 
	std::unordered_set<Location*>& visitedLocations)
{
	Location* newLocation = nullptr;
	for (std::vector<Location*>::const_iterator it = neighbouringLocations.begin() ; it != neighbouringLocations.end(); ++it)
	{
		Location* tempLoc = (&**it);
		if (visitedLocations.count(tempLoc) > 0)
		{
			// The current location already exists in visitedLocations, move to the next location
			continue;
		}
		visitedLocations.insert(tempLoc);
		if((tempLoc->getState() == 0) && (tempLoc->getExpectedYield() >= param.householdNeed) && isActive(tempLoc))  
		{
			// There are no other households living in this location and the expected yield satisfy the household needs
			newLocation = tempLoc;
			break;
		}
	}
	return newLocation;
}

Location* AnasaziModel::searchNeibourhoodforResidence(
	const std::vector<Location*>& neighbouringLocations, 
	std::unordered_set<Location*>& visitedLocations,
	int fieldExpectedYield)
{
	Location* newLocation = nullptr;
	std::vector<Location*> waterSources;
	std::vector<Location*> suitableLocations;

	std::unordered_set<Location*> visitedLocationsTemp(visitedLocations);

	for (std::vector<Location*>::const_iterator it = neighbouringLocations.begin() ; it != neighbouringLocations.end(); ++it)
	{
		Location* tempLoc = (&**it);
		if (visitedLocationsTemp.count(tempLoc) > 0)
		{
			// The current location already exists in visitedLocationsTemp, move to the next location
			continue;
		}
		visitedLocationsTemp.insert(tempLoc);
		if((tempLoc->getState() != 2) && (fieldExpectedYield > tempLoc->getExpectedYield()) && isActive(tempLoc))
		{
			// The current location is not a field and does not have a greater yield potential than the household's field
			suitableLocations.push_back(tempLoc);
		}
	}
	if(suitableLocations.empty()) {
		// No suitable household locations found, conduct the search again but relax the condition about potential yield
		for (std::vector<Location*>::const_iterator it = neighbouringLocations.begin() ; it != neighbouringLocations.end(); ++it)
		{
			Location* tempLoc = (&**it);
			if (visitedLocations.count(tempLoc) > 0)
			{
				// The current location already exists in visitedLocations, move to the next location
				continue;
			}
			visitedLocations.insert(tempLoc);
			if(tempLoc->getState() != 2 && isActive(tempLoc))			{
				// The current location is not a field
				suitableLocations.push_back(tempLoc);
			}
		}
	} else {
		// No need to relax the potential yield condition
		visitedLocations = visitedLocationsTemp;
	}

	if(suitableLocations.size() == 1) {
		// Only one suitable location found
		return suitableLocations[0];
	}

	if(suitableLocations.size() > 1) {

		// Search for water sources
		for (std::vector<Location*>::const_iterator it = neighbouringLocations.begin() ; it != neighbouringLocations.end(); ++it)
		{
			Location* tempLoc = (&**it);
			if(tempLoc->getWater())
				waterSources.push_back(tempLoc);
		}

		if(waterSources.empty()) {
			// If there are no water sources then return any suitable location
			return suitableLocations[0];
		}

		// More than one suitable location has been found, need to check which one is closer to a water source
		std::vector<int> point1, point2;
		std::vector<double> minDistances;
		for (std::vector<Location*>::const_iterator it1 = suitableLocations.begin(); it1 != suitableLocations.end(); ++it1)
		{
			locationSpace->getLocation((&**it1)->getId(), point1);
			std::vector<double> distances;
			for (std::vector<Location*>::iterator it2 = waterSources.begin(); it2 != waterSources.end(); ++it2)
			{
				locationSpace->getLocation((&**it2)->getId(), point2);
				double distance = sqrt(pow((point1[0]-point2[0]), 2) + pow((point1[1]-point2[1]), 2));
				distances.push_back(distance);
			}
			minDistances.push_back(*std::min_element(distances.begin(), distances.end()));
		}

		// Select the household location with the closest water source
		int minElementIndex = std::min_element(minDistances.begin(), minDistances.end()) - minDistances.begin();
		return suitableLocations[minElementIndex];
	}

	return newLocation;
}

void AnasaziModel::updateSoilFertility()
{
    for (int i = 0; i < boardSizeX; i++)
    {
        for (int j = 0; j < boardSizeY; j++)
        {
            Location* loc = locationSpace->getObjectAt(
                repast::Point<int>(i, j));

            if (loc != nullptr && isActive(loc))
            {
                loc->updateSoilQuality(
                    param.soilDegradation,
                    param.soilRecovery,
                    param.soilMinQuality);
            }
        }
    }
}

void AnasaziModel::updateTrustNetwork()
{
	if (!trustNet) return;
	std::vector<TrustNetwork::Member> members;
	repast::SharedContext<Household>::const_iterator it = context.begin();
	repast::SharedContext<Household>::const_iterator end = context.end();
	while (it != end)
	{
		Household* hh = (&**it);
		it++;
		std::vector<int> loc;
		householdSpace->getLocation(hh->getId(), loc);
		if (loc.empty() || hh->getAssignedField() == NULL) continue;
		TrustNetwork::Member m;
		m.household = hh; m.x = loc[0]; m.y = loc[1];
		members.push_back(m);
	}
	trustNet->step(year, members);
}




/* 
 * REACTIVE ENVIRONMENT
 */
// reads a number from model.props, or the default if the line is missing
static double propOr(repast::Properties* props, const std::string& key, double fallback)
{
	return props->contains(key) ? repast::strToDouble(props->getProperty(key)) : fallback;
}

// called once from initAgents, after map.csv is read
void AnasaziModel::setupEnvironment()
{
	if (!useReactiveEnvironment)
		return;

	// 1. settings from model.props
	ReactiveParams& p = envParams;
	p.level          = (int)propOr(props, "env.level", p.level);
	p.level          = std::max(0, std::min(2, p.level));   // keep it to 0, 1 or 2
	p.spinupYears    = (int)propOr(props, "env.spinup.years", p.spinupYears);
	p.vegGrowth      = propOr(props, "veg.growth",  p.vegGrowth);
	p.vegGrazing     = propOr(props, "veg.grazing", p.vegGrazing);
	p.soilAffectsVeg = useSoilFertility;                    // follow the soil feature's switch
	p.preyStart      = propOr(props, "prey.start",  p.preyStart);
	p.preyCap        = propOr(props, "prey.cap",    p.preyCap);
	p.preyGrowth     = propOr(props, "prey.growth", p.preyGrowth);
	p.preyMove       = propOr(props, "prey.move",   p.preyMove);
	p.predStart       = propOr(props, "pred.start",       p.predStart);
	p.predMove        = propOr(props, "pred.move",        p.predMove);
	p.predAttack      = propOr(props, "pred.attack",      p.predAttack);
	p.predMaxKill     = propOr(props, "pred.max.kill",    p.predMaxKill);
	p.predConversion  = propOr(props, "pred.conversion",  p.predConversion);
	p.predMortality   = propOr(props, "pred.mortality",   p.predMortality);
	p.predImmigration = propOr(props, "pred.immigration", p.predImmigration);
	p.huntRadius     = (int)propOr(props, "hunt.radius", p.huntRadius);
	p.huntRate       = propOr(props, "hunt.rate",   p.huntRate);
	p.huntMeat       = propOr(props, "hunt.meat.jackrabbit", p.huntMeat);
	p.recordSpinup   = propOr(props, "env.record.spinup", 0) != 0;
	p.cropDamageRate = propOr(props, "crop.damage.rate", p.cropDamageRate);   // NEW: default from ReactiveParams
	p.cropDamageMax  = propOr(props, "crop.damage.max",  p.cropDamageMax);    // NEW

	// 2. remember every tile once (tiles never move); vegetation was set in setZones
	cells.assign(boardSizeX * boardSizeY, nullptr);
	for (int x = 0; x < boardSizeX; x++)
		for (int y = 0; y < boardSizeY; y++)
			cells[x * boardSizeY + y] = locationSpace->getObjectAt(repast::Point<int>(x, y));

	// 2b. each valley tile's valley neighbours (up, down, left, right), and the starting prey
	const int dx[4] = {1, -1, 0, 0};
	const int dy[4] = {0, 0, 1, -1};
	neighbours.assign(cells.size(), std::vector<int>());
	for (int x = 0; x < boardSizeX; x++)
		for (int y = 0; y < boardSizeY; y++)
		{
			int i = x * boardSizeY + y;
			if (!cells[i]->isValley()) continue;
			for (int k = 0; k < 4; k++)
			{
				int nx = x + dx[k], ny = y + dy[k];
				if (nx < 0 || ny < 0 || nx >= boardSizeX || ny >= boardSizeY) continue;   // off the map
				int j = nx * boardSizeY + ny;
				if (cells[j]->isValley()) neighbours[i].push_back(j);
			}
			if (p.level >= 1) cells[i]->prey = p.preyStart;
			if (p.level >= 2) cells[i]->predators = p.predStart;
			valleyTiles++;
		}

	// 3. output file, opened before the spin-up so the spin-up can be recorded
	reactiveOut.open(outputdir + "/reactive_environment.csv");
	reactiveOut << "Year,MeanVegetation,MinVegetation,MeanPrey,TotalPrey,TotalPredators,PreyHunted,CropLostFraction"   // NEW column
	            << std::endl;

	// 4. let the environment settle before AD 800 (written as the years before start.year if recordSpinup)
	for (int i = 0; i < p.spinupYears; i++)
	{
		ecologyYear(true);
		if (p.recordSpinup) writeEnvironmentRow(param.startYear - p.spinupYears + i);
	}
}

// one year of ecology
void AnasaziModel::ecologyYear(bool spinUp)
{
	// wetness once per zone this year: this zone's yield / normal yield (0.75 .. 1.40)
	double f[9];
	for (int z = 0; z < 9; z++)
		f[z] = spinUp ? 1.0 : yieldFromPdsi(z, 2) / 821.0;

	// level 1 and 2: prey
	if (envParams.level >= 1)
	{
		movePrey();                                   // some prey spread to neighbouring tiles
		for (size_t i = 0; i < cells.size(); i++)
			if (cells[i]->isValley())
				cells[i]->growPrey(envParams);        // then breed, limited by vegetation
	}

	// level 2: predators
	if (envParams.level >= 2)
	{
		movePredators();                              // some predators spread to neighbouring tiles
		double immigrants = valleyTiles > 0 ? envParams.predImmigration / valleyTiles : 0;   // per tile
		for (size_t i = 0; i < cells.size(); i++)
			if (cells[i]->isValley())
				cells[i]->huntPrey(envParams, immigrants);   // eat prey, breed, die
	}

	// vegetation (all levels)
	for (size_t i = 0; i < cells.size(); i++)
	{
		Location* loc = cells[i];
		if (!loc->isValley()) continue;
		double grazing = (envParams.level >= 1) ? loc->prey / envParams.preyCap : 0;   // prey eat vegetation
		loc->growVegetation(f[loc->getZone()], envParams, grazing);
	}
}

// a fraction of every tile's prey spreads evenly to its valley neighbours
void AnasaziModel::movePrey()
{
	std::vector<double> arriving(cells.size(), 0.0);
	for (size_t i = 0; i < cells.size(); i++)
	{
		if (neighbours[i].empty()) continue;          // not valley, or no valley neighbours
		double leaving = envParams.preyMove * cells[i]->prey;
		cells[i]->prey -= leaving;
		double each = leaving / neighbours[i].size();
		for (size_t k = 0; k < neighbours[i].size(); k++)
			arriving[neighbours[i][k]] += each;
	}
	for (size_t i = 0; i < cells.size(); i++)
		cells[i]->prey += arriving[i];
}

// a fraction of every tile's predators spreads evenly to its valley neighbours
void AnasaziModel::movePredators()
{
	std::vector<double> arriving(cells.size(), 0.0);
	for (size_t i = 0; i < cells.size(); i++)
	{
		if (neighbours[i].empty()) continue;          // not valley, or no valley neighbours
		double leaving = envParams.predMove * cells[i]->predators;
		cells[i]->predators -= leaving;
		double each = leaving / neighbours[i].size();
		for (size_t k = 0; k < neighbours[i].size(); k++)
			arriving[neighbours[i][k]] += each;
	}
	for (size_t i = 0; i < cells.size(); i++)
		cells[i]->predators += arriving[i];
}

// called every year from doPerTick when the switch is on
// (crop damage itself happens in updateLocationProperties, right after each tile's yield is worked out)
void AnasaziModel::updateReactiveEnvironment()
{
	if (cells.empty())
		return;                                   // not set up
	ecologyYear(false);
	householdsHunt();
	writeEnvironmentRow(year);
}

// one row of reactive_environment.csv
void AnasaziModel::writeEnvironmentRow(int rowYear)
{
	double sum = 0, lowest = 1, preySum = 0, predSum = 0;
	int n = 0;
	for (size_t i = 0; i < cells.size(); i++)
	{
		if (cells[i]->isValley())
		{
			sum += cells[i]->vegetation;
			lowest = std::min(lowest, cells[i]->vegetation);
			preySum += cells[i]->prey;
			predSum += cells[i]->predators;
			n++;
		}
	}
	double cropLostFraction = cropGrown > 0 ? cropLost / cropGrown : 0;   // NEW: share of the farmed harvest prey ate this year
	reactiveOut << rowYear << "," << (n ? sum / n : 0) << "," << lowest << ","
	            << (n ? preySum / n : 0) << "," << preySum << "," << predSum << ","
	            << preyHunted << "," << cropLostFraction << std::endl;   // NEW value at the end
}

// every household takes a share of the prey within hunt.radius of its home; the meat goes into its food store
void AnasaziModel::householdsHunt()
{
	preyHunted = 0;
	if (envParams.level < 1 || envParams.huntRate <= 0)
		return;                                       // no prey, or hunting switched off

	int r = envParams.huntRadius;
	repast::SharedContext<Household>::const_iterator it  = context.begin();
	repast::SharedContext<Household>::const_iterator end = context.end();
	for (; it != end; ++it)
	{
		Household* household = (&**it);
		std::vector<int> home;
		householdSpace->getLocation(household->getId(), home);
		if (home.size() < 2) continue;                // not placed on the grid

		double caught = 0;
		for (int x = std::max(0, home[0] - r); x <= std::min(boardSizeX - 1, home[0] + r); x++)
			for (int y = std::max(0, home[1] - r); y <= std::min(boardSizeY - 1, home[1] + r); y++)
			{
				int dx = x - home[0], dy = y - home[1];
				if (dx * dx + dy * dy > r * r) continue;   // outside the circle
				Location* loc = cells[x * boardSizeY + y];
				if (!loc->isValley()) continue;            // no prey off the valley
				double taken = envParams.huntRate * loc->prey;
				loc->prey -= taken;
				caught += taken;
			}

		household->addFood(caught * envParams.huntMeat);
		preyHunted += caught;
	}
}