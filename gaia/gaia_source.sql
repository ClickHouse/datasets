-- Gaia DR3: the position, motion, distance and colour of 1.8 billion stars, measured by ESA's Gaia
-- spacecraft between 2014 and 2017. The catalogue modern astronomy measures the Milky Way against.
--
-- All 152 columns of gaia_source, typed from the ECSV header ESA ships inside the files themselves
-- rather than from inference. A column is Nullable here if and only if a missing value was actually
-- observed for it across three widely separated regions of sky; 102 of the 152 are. `parallax` is
-- one of them, because a source with only a two-parameter astrometric solution has no distance at
-- all, and writing zero would put the star at infinity.
ATTACH TABLE datasets.gaia_source UUID 'eaed5db3-64db-534d-9c24-7db186654a5a'
(
    solution_id                     Int64 CODEC(T64, ZSTD(3)),           -- Solution Identifier
    designation                     String,                              -- Unique source designation (unique across all Data Releases)
    source_id                       Int64 CODEC(Delta, ZSTD(3)),         -- Unique source identifier (unique within a particular Data Release)
    random_index                    Int64 CODEC(T64, ZSTD(3)),           -- Random index for use when selecting subsets
    ref_epoch                       Float64,                             -- Reference epoch [yr]
    ra                              Float64,                             -- Right ascension [deg]
    ra_error                        Float32,                             -- Standard error of right ascension [mas]
    dec                             Float64,                             -- Declination [deg]
    dec_error                       Float32,                             -- Standard error of declination [mas]
    parallax                        Nullable(Float64),                   -- Parallax [mas]
    parallax_error                  Nullable(Float32),                   -- Standard error of parallax [mas]
    parallax_over_error             Nullable(Float32),                   -- Parallax divided by its standard error
    pm                              Nullable(Float32),                   -- Total proper motion [mas.yr**-1]
    pmra                            Nullable(Float64),                   -- Proper motion in right ascension direction [mas.yr**-1]
    pmra_error                      Nullable(Float32),                   -- Standard error of proper motion in right ascension direction [mas.yr**-1]
    pmdec                           Nullable(Float64),                   -- Proper motion in declination direction [mas.yr**-1]
    pmdec_error                     Nullable(Float32),                   -- Standard error of proper motion in declination direction [mas.yr**-1]
    ra_dec_corr                     Float32,                             -- Correlation between right ascension and declination
    ra_parallax_corr                Nullable(Float32),                   -- Correlation between right ascension and parallax
    ra_pmra_corr                    Nullable(Float32),                   -- Correlation between right ascension and proper motion in right ascension
    ra_pmdec_corr                   Nullable(Float32),                   -- Correlation between right ascension and proper motion in declination
    dec_parallax_corr               Nullable(Float32),                   -- Correlation between declination and parallax
    dec_pmra_corr                   Nullable(Float32),                   -- Correlation between declination and proper motion in right ascension
    dec_pmdec_corr                  Nullable(Float32),                   -- Correlation between declination and proper motion in declination
    parallax_pmra_corr              Nullable(Float32),                   -- Correlation between parallax and proper motion in right ascension
    parallax_pmdec_corr             Nullable(Float32),                   -- Correlation between parallax and proper motion in declination
    pmra_pmdec_corr                 Nullable(Float32),                   -- Correlation between proper motion in right ascension and proper motion in declination
    astrometric_n_obs_al            Int16 CODEC(T64, ZSTD(3)),           -- Total number of observations in the along-scan (AL) direction
    astrometric_n_obs_ac            Int16 CODEC(T64, ZSTD(3)),           -- Total number of observations in the across-scan (AC) direction
    astrometric_n_good_obs_al       Int16 CODEC(T64, ZSTD(3)),           -- Number of good observations in the along-scan (AL) direction
    astrometric_n_bad_obs_al        Int16 CODEC(T64, ZSTD(3)),           -- Number of bad observations in the along-scan (AL) direction
    astrometric_gof_al              Float32,                             -- Goodness of fit statistic of model wrt along-scan observations
    astrometric_chi2_al             Float32,                             -- AL chi-square value
    astrometric_excess_noise        Float32,                             -- Excess noise of the source [mas]
    astrometric_excess_noise_sig    Float32,                             -- Significance of excess noise
    astrometric_params_solved       Int8 CODEC(T64, ZSTD(3)),            -- Which parameters have been solved for?
    astrometric_primary_flag        Bool,                                -- Primary or seconday
    nu_eff_used_in_astrometry       Nullable(Float32),                   -- Effective wavenumber of the source used in the astrometric solution [um**-1]
    pseudocolour                    Nullable(Float32),                   -- Astrometrically estimated pseudocolour of the source [um**-1]
    pseudocolour_error              Nullable(Float32),                   -- Standard error of the pseudocolour of the source [um**-1]
    ra_pseudocolour_corr            Nullable(Float32),                   -- Correlation between right ascension and pseudocolour
    dec_pseudocolour_corr           Nullable(Float32),                   -- Correlation between declination and pseudocolour
    parallax_pseudocolour_corr      Nullable(Float32),                   -- Correlation between parallax and pseudocolour
    pmra_pseudocolour_corr          Nullable(Float32),                   -- Correlation between proper motion in right asension and pseudocolour
    pmdec_pseudocolour_corr         Nullable(Float32),                   -- Correlation between proper motion in declination and pseudocolour
    astrometric_matched_transits    Int16 CODEC(T64, ZSTD(3)),           -- Matched FOV transits used in the AGIS solution
    visibility_periods_used         Int16 CODEC(T64, ZSTD(3)),           -- Number of visibility periods used in Astrometric solution
    astrometric_sigma5d_max         Float32,                             -- The longest semi-major axis of the 5-d error ellipsoid [mas]
    matched_transits                Int16 CODEC(T64, ZSTD(3)),           -- The number of transits matched to this source
    new_matched_transits            Int16 CODEC(T64, ZSTD(3)),           -- The number of transits newly incorporated into an existing source in the current cycle
    matched_transits_removed        Int16 CODEC(T64, ZSTD(3)),           -- The number of transits removed from an existing source in the current cycle
    ipd_gof_harmonic_amplitude      Float32,                             -- Amplitude of the IPD GoF versus position angle of scan
    ipd_gof_harmonic_phase          Float32,                             -- Phase of the IPD GoF versus position angle of scan [deg]
    ipd_frac_multi_peak             Int8 CODEC(T64, ZSTD(3)),            -- Percent of successful-IPD windows with more than one peak
    ipd_frac_odd_win                Int8 CODEC(T64, ZSTD(3)),            -- Percent of transits with truncated windows or multiple gate
    ruwe                            Nullable(Float32),                   -- Renormalised unit weight error
    scan_direction_strength_k1      Nullable(Float32),                   -- Degree of concentration of scan directions across the source
    scan_direction_strength_k2      Nullable(Float32),                   -- Degree of concentration of scan directions across the source
    scan_direction_strength_k3      Nullable(Float32),                   -- Degree of concentration of scan directions across the source
    scan_direction_strength_k4      Nullable(Float32),                   -- Degree of concentration of scan directions across the source
    scan_direction_mean_k1          Nullable(Float32),                   -- Mean position angle of scan directions across the source [deg]
    scan_direction_mean_k2          Nullable(Float32),                   -- Mean position angle of scan directions across the source [deg]
    scan_direction_mean_k3          Nullable(Float32),                   -- Mean position angle of scan directions across the source [deg]
    scan_direction_mean_k4          Nullable(Float32),                   -- Mean position angle of scan directions across the source [deg]
    duplicated_source               Bool,                                -- Source with multiple source identifiers
    phot_g_n_obs                    Int16 CODEC(T64, ZSTD(3)),           -- Number of observations contributing to G photometry
    phot_g_mean_flux                Nullable(Float64),                   -- G-band mean flux ['electron'.s**-1]
    phot_g_mean_flux_error          Nullable(Float32),                   -- Error on G-band mean flux ['electron'.s**-1]
    phot_g_mean_flux_over_error     Nullable(Float32),                   -- G-band mean flux divided by its error
    phot_g_mean_mag                 Nullable(Float32),                   -- G-band mean magnitude [mag]
    phot_bp_n_obs                   Int16 CODEC(T64, ZSTD(3)),           -- Number of observations contributing to BP photometry
    phot_bp_mean_flux               Nullable(Float64),                   -- Integrated BP mean flux ['electron'.s**-1]
    phot_bp_mean_flux_error         Nullable(Float32),                   -- Error on the integrated BP mean flux ['electron'.s**-1]
    phot_bp_mean_flux_over_error    Nullable(Float32),                   -- Integrated BP mean flux divided by its error
    phot_bp_mean_mag                Nullable(Float32),                   -- Integrated BP mean magnitude [mag]
    phot_rp_n_obs                   Int16 CODEC(T64, ZSTD(3)),           -- Number of observations contributing to RP photometry
    phot_rp_mean_flux               Nullable(Float64),                   -- Integrated RP mean flux ['electron'.s**-1]
    phot_rp_mean_flux_error         Nullable(Float32),                   -- Error on the integrated RP mean flux ['electron'.s**-1]
    phot_rp_mean_flux_over_error    Nullable(Float32),                   -- Integrated RP mean flux divided by its error
    phot_rp_mean_mag                Nullable(Float32),                   -- Integrated RP mean magnitude [mag]
    phot_bp_rp_excess_factor        Nullable(Float32),                   -- BP/RP excess factor
    phot_bp_n_contaminated_transits Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of BP contaminated transits
    phot_bp_n_blended_transits      Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of BP blended transits
    phot_rp_n_contaminated_transits Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of RP contaminated transits
    phot_rp_n_blended_transits      Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of RP blended transits
    phot_proc_mode                  Nullable(Int8) CODEC(T64, ZSTD(3)),  -- Photometry processing mode
    bp_rp                           Nullable(Float32),                   -- BP - RP colour [mag]
    bp_g                            Nullable(Float32),                   -- BP - G colour [mag]
    g_rp                            Nullable(Float32),                   -- G - RP colour [mag]
    radial_velocity                 Nullable(Float32),                   -- Radial velocity [km.s**-1]
    radial_velocity_error           Nullable(Float32),                   -- Radial velocity error [km.s**-1]
    rv_method_used                  Nullable(Int8) CODEC(T64, ZSTD(3)),  -- Method used to obtain the radial velocity
    rv_nb_transits                  Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of transits used to compute the radial velocity
    rv_nb_deblended_transits        Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of valid transits that have undergone deblending
    rv_visibility_periods_used      Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of visibility periods used to estimate the radial velocity
    rv_expected_sig_to_noise        Nullable(Float32),                   -- Expected signal to noise ratio in the combination of the spectra used to obtain the...
    rv_renormalised_gof             Nullable(Float32),                   -- Radial velocity renormalised goodness of fit
    rv_chisq_pvalue                 Nullable(Float32),                   -- P-value for constancy based on a chi-squared criterion
    rv_time_duration                Nullable(Float32),                   -- Time coverage of the radial velocity time series [d]
    rv_amplitude_robust             Nullable(Float32),                   -- Total amplitude in the radial velocity time series after outlier removal [km.s**-1]
    rv_template_teff                Nullable(Float32),                   -- Teff of the template used to compute the radial velocity [K]
    rv_template_logg                Nullable(Float32),                   -- Logg of the template used to compute the radial velocity [log(cm.s**-2)]
    rv_template_fe_h                Nullable(Float32),                   -- [Fe/H] of the template used to compute the radial velocityy ['dex']
    rv_atm_param_origin             Nullable(Int16) CODEC(T64, ZSTD(3)), -- Origin of the atmospheric parameters associated to the template
    vbroad                          Nullable(Float32),                   -- Spectral line broadening parameter [km.s**-1]
    vbroad_error                    Nullable(Float32),                   -- Uncertainty on the spectral line broadening [km.s**-1]
    vbroad_nb_transits              Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of transits used to compute vbroad
    grvs_mag                        Nullable(Float32),                   -- Integrated Grvs magnitude [mag]
    grvs_mag_error                  Nullable(Float32),                   -- Grvs magnitude uncertainty [mag]
    grvs_mag_nb_transits            Nullable(Int16) CODEC(T64, ZSTD(3)), -- Number of transits used to compute Grvs
    rvs_spec_sig_to_noise           Nullable(Float32),                   -- Signal to noise ratio in the mean RVS spectrum
    phot_variable_flag              LowCardinality(String),              -- Photometric variability flag
    l                               Float64,                             -- Galactic longitude [deg]
    b                               Float64,                             -- Galactic latitude [deg]
    ecl_lon                         Float64,                             -- Ecliptic longitude [deg]
    ecl_lat                         Float64,                             -- Ecliptic latitude [deg]
    in_qso_candidates               Bool,                                -- Flag indicating the availability of additional information in the QSO candidates table
    in_galaxy_candidates            Bool,                                -- Flag indicating the availability of additional information in the galaxy candidates...
    non_single_star                 Int16 CODEC(T64, ZSTD(3)),           -- Flag indicating the availability of additional information in the various Non-Singl...
    has_xp_continuous               Bool,                                -- Flag indicating the availability of mean BP/RP spectrum in continuous representatio...
    has_xp_sampled                  Bool,                                -- Flag indicating the availability of mean BP/RP spectrum in sampled form for this so...
    has_rvs                         Bool,                                -- Flag indicating the availability of mean RVS spectrum for this source
    has_epoch_photometry            Bool,                                -- Flag indicating the availability of epoch photometry for this source
    has_epoch_rv                    Bool,                                -- Flag indicating the availability of epoch radial velocity for this source
    has_mcmc_gspphot                Bool,                                -- Flag indicating the availability of GSP-Phot MCMC samples for this source
    has_mcmc_msc                    Bool,                                -- Flag indicating the availability of MSC MCMC samples for this source
    in_andromeda_survey             Bool,                                -- Flag indicating that the source is present in the Gaia Andromeda Photometric Survey...
    classprob_dsc_combmod_quasar    Nullable(Float32),                   -- Probability from DSC-Combmod of being a quasar (data used: BP/RP spectrum, photomet...
    classprob_dsc_combmod_galaxy    Nullable(Float32),                   -- Probability from DSC-Combmod of being a galaxy (data used: BP/RP spectrum, photomet...
    classprob_dsc_combmod_star      Nullable(Float32),                   -- Probability from DSC-Combmod of being a single star (but not a white dwarf) (data u...
    teff_gspphot                    Nullable(Float32),                   -- Effective temperature from GSP-Phot Aeneas best library using BP/RP spectra [K]
    teff_gspphot_lower              Nullable(Float32),                   -- Lower confidence level (16%) of effective temperature from GSP-Phot Aeneas best lib...
    teff_gspphot_upper              Nullable(Float32),                   -- Upper confidence level (84%) of effective temperature from GSP-Phot Aeneas best lib...
    logg_gspphot                    Nullable(Float32),                   -- Surface gravity from GSP-Phot Aeneas best library using BP/RP spectra [log(cm.s**-2)]
    logg_gspphot_lower              Nullable(Float32),                   -- Lower confidence level (16%) of surface gravity from GSP-Phot Aeneas best library u...
    logg_gspphot_upper              Nullable(Float32),                   -- Upper confidence level (84%) of surface gravity from GSP-Phot Aeneas best library u...
    mh_gspphot                      Nullable(Float32),                   -- Iron abundance from GSP-Phot Aeneas best library using BP/RP spectra ['dex']
    mh_gspphot_lower                Nullable(Float32),                   -- Lower confidence level (16%) of iron abundance from GSP-Phot Aeneas best library us...
    mh_gspphot_upper                Nullable(Float32),                   -- Upper confidence level (84%) of iron abundance from GSP-Phot Aeneas best library us...
    distance_gspphot                Nullable(Float32),                   -- Distance from GSP-Phot Aeneas best library using BP/RP spectra [pc]
    distance_gspphot_lower          Nullable(Float32),                   -- Lower confidence level (16%) of distance from GSP-Phot Aeneas best library using BP...
    distance_gspphot_upper          Nullable(Float32),                   -- Upper confidence level (84%) of distance from GSP-Phot Aeneas best library using BP...
    azero_gspphot                   Nullable(Float32),                   -- Monochromatic extinction $A_0$ at 547.7nm from GSP-Phot Aeneas best library using B...
    azero_gspphot_lower             Nullable(Float32),                   -- Lower confidence level (16%) of monochromatic extinction $A_0$ at 547.7nm from GSP-...
    azero_gspphot_upper             Nullable(Float32),                   -- Upper confidence level (84%) of monochromatic extinction $A_0$ at 547.7nm from GSP-...
    ag_gspphot                      Nullable(Float32),                   -- Extinction in G band from GSP-Phot Aeneas best library using BP/RP spectra [mag]
    ag_gspphot_lower                Nullable(Float32),                   -- Lower confidence level (16%) of extinction in G band from GSP-Phot Aeneas best libr...
    ag_gspphot_upper                Nullable(Float32),                   -- Upper confidence level (84%) of extinction in G band from GSP-Phot Aeneas best libr...
    ebpminrp_gspphot                Nullable(Float32),                   -- Reddening $E(G_{\rm BP} - G_{\rm RP})$ from GSP-Phot Aeneas best library using BP/R...
    ebpminrp_gspphot_lower          Nullable(Float32),                   -- Lower confidence level (16%) of reddening  $E(G_{\rm BP} - G_{\rm RP})$ from GSP-Ph...
    ebpminrp_gspphot_upper          Nullable(Float32),                   -- Upper confidence level (84%) of reddening  $E(G_{\rm BP} - G_{\rm RP})$ from GSP-Ph...
    libname_gspphot                 LowCardinality(Nullable(String))     -- Name of library that achieves the highest mean log-posterior in MCMC samples and wa...
)
-- Codecs only where they beat the server's own default, which since 26.10 is ZSTD(3) for any part
-- over about 100 MiB. On the floats an explicit ZSTD(3) is byte-for-byte what the default already
-- does - 179,187,115 either way on a test file - so it is not written here. T64 on the integers and
-- Delta on the monotonic source_id are what remain, and they are worth 0.95% on top of the default.
-- Against the older LZ4 default the same file went 225,571,690 -> 182,368,142, which is why this
-- schema carried a codec on every numeric column until the server learned to do it.
ENGINE = ReplacingMergeTree
-- source_id is a sky position: its top bits are the star's HEALPix level 12 index, so ordering by it
-- orders by location - and ESA's files are already split and sorted the same way, one per range of
-- HEALPix level 8 pixels. A cone search reads a contiguous run of the table.
ORDER BY source_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
