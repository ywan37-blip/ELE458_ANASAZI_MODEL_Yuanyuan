#ifndef LOCATION
#define LOCATION

#include <repast_hpc/AgentId.h>
#include <repast_hpc/SharedDiscreteSpace.h>
#include <vector>
#include <algorithm>


// reactive environment settings (defaults; model.props overrides them)
struct ReactiveParams {
    int    level = 1;              // 0 = vegetation, 1 = + prey, 2 = + predators
    int    spinupYears = 200;
    double vegGrowth = 0.5;
    double vegGrazing = 0.3;
    bool   soilAffectsVeg = false;
    double preyStart = 1.0;        // prey per hectare at the start
    double preyCap = 2.0;          // prey per hectare a fully vegetated tile can hold
    double preyGrowth = 0.5;       // breeding rate per year
    double preyMove = 0.1;         // fraction of a tile's prey that moves to neighbours each year
    double predStart = 0.002;      // predators per hectare at the start
    double predMove = 0.3;         // fraction of a tile's predators that moves to neighbours each year
    double predAttack = 160;       // hectares a predator effectively searches per year
    double predMaxKill = 150;      // most prey one predator can eat per year
    double predConversion = 0.004; // new predators per prey eaten
    double predMortality = 0.3;    // fraction of predators that die each year
    double predImmigration = 1.0;  // predators arriving per year across the whole valley
    int    huntRadius = 5;         // cells (100 m each) from home that a household hunts over
    double huntRate = 0.1;         // share of the prey in range taken per year (0 = no hunting)
    double huntMeat = 0.5;         // kg of maize-equivalent food per prey animal
    double cropDamageRate = 0.1;   // harvest fraction lost per (prey / preyCap)
    double cropDamageMax  = 0.5;   // most a tile can lose
    bool   recordSpinup = false;   // write the spin-up years to reactive_environment.csv
};

class Location{
private:
    repast::AgentId LocationID;

    int state;
    /*
    0 - empty
    1 - household
    2 - field*/
    int zone;
    /*Empty         - 0
    Natural         - 1
    Kinbiko         - 2
    Uplands         - 3
    North           - 4
    General         - 5
    North Dunes     - 6
    Mid Dunes       - 7
    Mid             - 8*/
    int maizeZone;
    /*Empty         - 0
    No_Yield        - 1
    Yield_1         - 2 || North and Mid Valley, Kinbiko Canyon
    Yield_2         - 3 || General Valley
    Yield_3         - 4 || Arable Uplands
    Sand_dune       - 5 || Dunes */
    bool isWater;

    struct WaterSource
    {
        int waterType;
        int startYear;
        int endYear;
        bool isWater;
    };
    std::vector<WaterSource> waterSources;

    //int presentHarvest;
    int expectedHarvest;
    double soilQuality;
    double initialSoilQuality;     // dynamic soil: what an empty tile recovers back to
    double vegetationStart;


public:
    Location(repast::AgentId FieldID, double soilQual, double vegStart = 1.0);
    Location();
    ~Location();

    void setZones(int z, int mz);
    void setState(int s);
    void addWaterSource(int waterType, int startYear, int endYear);

    virtual repast::AgentId& getId() { return LocationID; }
    virtual const repast::AgentId& getId() const { return LocationID; }

    int getExpectedYield();
    double getSoilQuality();

    // dynamic soil: farmed fields lose quality, empty tiles recover towards their starting value
    void updateSoilQuality(double degradationRate, double recoveryRate, double minSoilQuality);

    // reactive environment
    // vegetation
    double vegetation = 0;
    bool isValley() { return zone != 0 && zone != 99; }
    void growVegetation(double f, const ReactiveParams& p, double grazing);
    // prey
    double prey = 0;                                                  // prey per hectare on this tile
    void growPrey(const ReactiveParams& p);
    double cropDamage(double rate, double maxLoss, double preyCap);   // cuts expectedHarvest, returns kg lost
    // predators
    double predators = 0;                                             // predators per hectare on this tile
    void huntPrey(const ReactiveParams& p, double immigrants);

    int getZone();
    int getMaizeZone();
    bool getWater();
    int getState();

    void checkWater(bool existStreams, bool existAlluvium, int x, int y, int year);
    void calculateYield(int y, double Ha, double gen);
};

#endif