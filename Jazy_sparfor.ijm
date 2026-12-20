/*
SURFOR / PAROR / SPAROR — ImageJ macro

Processes the CURRENT image plane on a temporary duplicate.
Source-image pixels are not modified.

INPUT
  An image with an existing threshold, or a binary mask with
  explicitly selected foreground polarity.

COORDINATE AND ANGLE CONVENTIONS
  Image coordinates:       x rightward, y downward!
  Analysis coordinates:    x rightward, y upward!

  The conversion is made ONCE, before any measurements:
      x =  pixelX * pixelWidth
      y = -pixelY * pixelHeight

  Calibration origins are omitted because translations do not affect
  segment direction or projection widths.

  Rose angles:
      atan2(dy, dx), modulo PI.
      Positive angles are counterclockwise on the displayed plot.

  Projection functions:
      Projection onto the x-axis of particles rotated ccw in image coordinates!
      SURFOR: sum |dx*cos(alpha) - dy*sin(alpha)|.
      PAROR: projection widths evaluated at direction -alpha.
  Consequently, both functions use the same rotation convention.

  
STATISTICS
    Length-weighted, unbinned doubled-angle moments.
    Approximate particle-clustered delta-method confidence intervals.
    Independent particles are assumed.

  
RESULTS TABLE
    pAngle_surf: Rotation parameter for the SURFOR projection function, 0–180°.
    pLength_surf: Total projected boundary-segment length, normalized to its maximum.
    pAngle_par: Rotation parameter for the PAROR projection function, 0–180°.
    pLength_par: Sum of particle projection widths, normalized to its maximum.
    cShape_x: Centered, scaled characteristic-shape vertex x-coordinate; dimensionless.
    cShape_y: Centered, scaled characteristic-shape vertex y-coordinate; dimensionless.
    rose_x_surf: SURFOR rose drawing x-coordinate; dimensionless.
    rose_y_surf: SURFOR rose drawing y-coordinate; dimensionless.
    rho_surf: Normalized SURFOR rose radius; zero at drawing separators.
    azi_surf: Signed angle of the SURFOR drawing point; zero placeholder at the origin.
    rose_x_par: PAROR rose drawing x-coordinate; dimensionless.
    rose_y_par: PAROR rose drawing y-coordinate; dimensionless.
    rho_par: Normalized PAROR rose radius; zero at drawing separators.
    azi_par: Signed angle of the PAROR drawing point; zero placeholder at the origin.
    rose_x_spa: SPAROR rose drawing x-coordinate; dimensionless.
    rose_y_spa: SPAROR rose drawing y-coordinate; dimensionless.
    rho_spa: Normalized SPAROR rose radius; zero at drawing separators.
    azi_spa: Signed angle of the SPAROR drawing point; zero placeholder at the origin.
    binCenter_surf_deg: Center angle of each SURFOR direction bin.
    binWeight_surf: Sum of boundary-segment lengths in each SURFOR bin.
    binRelative_surf: SURFOR bin weight divided by the largest SURFOR bin weight.
    binCenter_par_spa_deg: Center angle of each PAROR/SPAROR direction bin.
    binWeight_par: Sum of particle maximum projection widths in each PAROR bin.
    binRelative_par: PAROR bin weight divided by the largest PAROR bin weight.
    binWeight_spa: Sum of perpendicular-to-minimum projection widths in each SPAROR bin.
    binRelative_spa: SPAROR bin weight divided by the largest SPAROR bin weight.
    axis_par_deg: Per-particle direction of the maximum sampled projection width.
    axisWeight_par: Per-particle maximum sampled projection width.
    axis_spa_deg: Per-particle direction perpendicular to the minimum sampled projection direction.
    axisWeight_spa: Per-particle projection width along the SPAROR direction.
    Stat_method: Statistics method: SURFOR, PAROR, or SPAROR.
    Stat_particles: Number of positive-weight particles contributing to the statistics.
    Stat_R: Length-weighted axial resultant length, 0–1; larger values indicate stronger second-moment alignment.
    Stat_lambda_min: Smaller normalized orientation-tensor eigenvalue: (1 − R)/2.
    Stat_lambda_max: Larger normalized orientation-tensor eigenvalue: (1 + R)/2.
    Stat_mean_deg: Unbinned, length-weighted mean axial direction.
    Stat_CI95_halfwidth_deg: Approximate particle-clustered 95% confidence-interval half-width around the mean axis.
    Stat_SE_deg: Approximate particle-clustered standard error of the mean axis.
    
    // only in the logs:
    cShape_ortho_asymmetry: [0;100] Estimated fraction of cShape area outside its best reflection. A perfectly orthorhombic shape would be 0%. No shape can be larger 50%. Realistically, measures are usually < 10%.
    cShape_mirror_axis_deg: Best-fitting mirror-axis direction, modulo 90°. The perpendicular partner is this direction + 90°.

REFERENCES
Original surfor/paror programs were developed by Renee Heilbronner, see:
Panozzo, R., 1983. Two-dimensional analysis of shape fabric using projections of digitized
                   lines in a plane. Tectonophysics, 95: 279-294.
Panozzo R., 1984.  Two-dimensional strain from the orientation of lines in a plane. J Struct
                   Geol 6:215–221
*/

macro "sparfor [S]" {

    // ============================================================
    // 1. input and settings
    // ============================================================

    if (nImages == 0)
        exit("Open a thresholded image or binary mask first.");

    if (bitDepth == 24)
        exit("Use a grayscale thresholded image or binary mask, not RGB.");

    sourceID = getImageID();
    sourceTitle = getTitle();

    getThreshold(thresholdLow, thresholdHigh);
    hasThreshold = thresholdLow != -1;
    binaryInput = is("binary");

    if (!hasThreshold && !binaryInput)
        exit(
            "The image has no threshold and is not binary.\n" +
            "Set the particle threshold, then run the macro again."
        );

    Dialog.create("SURFOR / PAROR / SPAROR");
    Dialog.addMessage(
        "Processes the current image plane only.\n" +
        "Existing thresholds take precedence over binary-mask polarity.\n" +
        "Analysis angles use x rightward and y upward."
    );
    Dialog.addNumber("Outline interpolation interval (pixels):", 3);
    Dialog.addNumber("PAROR/SPAROR angular step (degrees):", 3);
    Dialog.addNumber("SURFOR angular bin width (degrees):", 3);
    Dialog.addNumber("Minimum particle area (pixel squared):", 30);
    Dialog.addCheckbox("Exclude particles touching image edges", true);
    Dialog.addCheckbox(
        "Binary mask without threshold: particles are white",
        true
    );
    Dialog.addCheckbox("Show mean and 95% CI markers", true);
    
    Dialog.show();

    codist = Dialog.getNumber();
    binwp = Dialog.getNumber();
    binw = Dialog.getNumber();
    minAreaPixels = Dialog.getNumber();
    excludeEdges = Dialog.getCheckbox();
    whiteParticles = Dialog.getCheckbox();
    showMeanAndCI = Dialog.getCheckbox();
    
    
    if (isNaN(codist) || codist <= 0)
        exit("Outline interpolation interval must be positive.");

    if (isNaN(minAreaPixels) || minAreaPixels < 0)
        exit("Minimum particle area must be zero or positive.");

    nbinsp = checkedHalfCircleBins(binwp);
    nbins = checkedHalfCircleBins(binw);

    if (nbinsp < 2 || nbins < 2)
        exit("Use at least two angular samples over 180 degrees.");

    deltap = newArray(nbinsp);
    deltas = newArray(nbins);

    for (j = 0; j < nbinsp; j++)
        deltap[j] = j * PI / nbinsp;

    for (j = 0; j < nbins; j++)
        deltas[j] = j * PI / nbins;

    // ============================================================
    // 2. working copy and particle detection
    // ============================================================

    selectImage(sourceID);
    run("Select None");

    // No "duplicate" option: copy the current plane, not the stack.
    run("Duplicate...", "title=Sparfor_work");
    workID = getImageID();

    if (hasThreshold) {
        setThreshold(thresholdLow, thresholdHigh);
    } else {
        if (whiteParticles)
            setThreshold(255, 255);
        else
            setThreshold(0, 0);
    }

    getPixelSize(lengthUnit, pixelWidth, pixelHeight, pixelDepth);

    if (isNaN(pixelWidth) || isNaN(pixelHeight) ||
        pixelWidth <= 0 || pixelHeight <= 0)
        stopSparfor(workID, sourceID, "Invalid spatial calibration.");

    minAreaScaled = minAreaPixels * pixelWidth * pixelHeight;

    // No inverted measurement Y; the coordinate conversion below
    // is the single explicit source of the analysis convention.
    run("Set Measurements...", "area perimeter redirect=None decimal=6");

    particleOptions =
        "size=" + d2s(minAreaScaled, 12) +
        "-Infinity circularity=0.00-1.00" +
        " show=Nothing display clear record";

    if (excludeEdges)
        particleOptions = particleOptions + " exclude";

    run("Analyze Particles...", particleOptions);

    nPart = nResults;

    if (nPart == 0)
        stopSparfor(
            workID, sourceID,
            "No particles passed the detection settings.\n\n" +
            "Minimum area: " + minAreaPixels + " pixel squared.\n" +
            "Check threshold/foreground polarity and edge exclusion.\n" +
            "Source-image pixels have not been modified."
        );

    startX = newArray(nPart);
    startY = newArray(nPart);

    for (i = 0; i < nPart; i++) {

        startX[i] = getResult("XStart", i);
        startY[i] = getResult("YStart", i);

        if (isNaN(startX[i]) || isNaN(startY[i]))
            stopSparfor(
                workID, sourceID,
                "Analyze Particles did not provide valid XStart/YStart.\n" +
                "The Record starts option is required."
            );
    }

    print("------------------------------------");
    print("SURFOR / PAROR / SPAROR");
    print("Source: " + sourceTitle);
    print("Detected particles: " + nPart);
    print("Minimum area: " + minAreaPixels + " pixel squared");
    print("Length unit: " + lengthUnit);
    print("Analysis coordinates: x rightward, y upward.");
    print("Rose angles: counterclockwise from +x, modulo 180 degrees.");
    print("Projection onto x-axis: rotation of particle ccw.");

    // ============================================================
    // 3. accumulators
    // ============================================================

    totalPlength = newArray(nbinsp);
    xproj = newArray(nbins);
    histSUR = newArray(nbins);

    maxPLPart = newArray(nPart);
    maxdeltapPL = newArray(nPart);
    sparPL = newArray(nPart);
    spardeltaPL = newArray(nPart);

    surfC = newArray(nPart);
    surfS = newArray(nPart);
    surfW = newArray(nPart);

    cosDeltaSUR = newArray(nbins);
    sinDeltaSUR = newArray(nbins);

    for (j = 0; j < nbins; j++) {
        cosDeltaSUR[j] = cos(deltas[j]);
        sinDeltaSUR[j] = sin(deltas[j]);
    }

    c = 0;
    tiedMaxParticles = 0;
    tiedMinParticles = 0;

    // ============================================================
    // 4. particle measurements
    // ============================================================

    setBatchMode(true);

    for (i = 0; i < nPart; i++) {

        selectImage(workID);
        run("Select None");

        // Starts remain in original IMAGE coordinates.
        doWand(startX[i], startY[i]);

        if (selectionType() == -1)
            stopSparfor(
                workID, sourceID,
                "Could not trace particle " + (i + 1) + "."
            );

        run("Interpolate", "interval=" + codist + " smooth adjust");
        getSelectionCoordinates(x, y);

        if (x.length < 3)
            stopSparfor(
                workID, sourceID,
                "Particle " + (i + 1) +
                " has fewer than three outline vertices.\n" +
                "Try a smaller interpolation interval."
            );

        // IMPORTANT: convert IMAGE coordinates to ANALYSIS coordinates.
        // Apply this once only. All downstream quantities use these x,y.
        for (k = 0; k < x.length; k++) {
            x[k] =  x[k] * pixelWidth;
            y[k] = -y[k] * pixelHeight;
        }

        // --------------------------------------------------------
        // SURFOR
        // --------------------------------------------------------

        for (seg = 0; seg < x.length; seg++) {

            nextSeg = (seg + 1) % x.length;

            segDX = x[nextSeg] - x[seg];
            segDY = y[nextSeg] - y[seg];

            segLength = sqrt(segDX * segDX + segDY * segDY);

            if (segLength > 0) {

                segAngle = atan2(segDY, segDX);

                surfC[i] = surfC[i] +
                    segLength * cos(2 * segAngle);

                surfS[i] = surfS[i] +
                    segLength * sin(2 * segAngle);

                surfW[i] = surfW[i] + segLength;

                binpos = axialBin(segAngle, nbins);
                histSUR[binpos] = histSUR[binpos] + segLength;

                // Rotation alpha:
                // x' = x*cos(alpha) - y*sin(alpha).
                // Equivalent to length*|cos(segAngle + alpha)|.
                for (j = 0; j < nbins; j++) {
                    xproj[j] = xproj[j] +
                        abs(
                            segDX * cosDeltaSUR[j] -
                            segDY * sinDeltaSUR[j]
                        );
                }
            }
        }

        // --------------------------------------------------------
        // PAROR: widths along ANALYSIS direction axes
        // --------------------------------------------------------

        pLengthx = newArray(nbinsp);

        for (j = 0; j < nbinsp; j++)
            pLengthx[j] = projectionWidth(x, y, deltap[j]);

        maxPLPartid = 0;
        minPLPartid = 0;

        for (j = 1; j < nbinsp; j++) {

            if (pLengthx[j] > pLengthx[maxPLPartid])
                maxPLPartid = j;

            if (pLengthx[j] < pLengthx[minPLPartid])
                minPLPartid = j;
        }

        maxWidth = pLengthx[maxPLPartid];
        minWidth = pLengthx[minPLPartid];

        if (isNaN(maxWidth))
            stopSparfor(
                workID, sourceID,
                "Invalid projection width for particle " + (i + 1) + "."
            );

        if (maxWidth > 0) {

            maxPLPart[c] = maxWidth;
            maxdeltapPL[c] = deltap[maxPLPartid];

            // SPAROR: perpendicular to the sampled minimum direction.
            perpAngle = wrapAxial(deltap[minPLPartid] + PI / 2);

            sparPL[c] = projectionWidth(x, y, perpAngle);
            spardeltaPL[c] = perpAngle;

            maxTies = 0;
            minTies = 0;
            tieTolerance = 1e-10 * maxWidth;

            for (j = 0; j < nbinsp; j++) {

                if (abs(pLengthx[j] - maxWidth) <= tieTolerance)
                    maxTies++;

                if (abs(pLengthx[j] - minWidth) <= tieTolerance)
                    minTies++;
            }

            if (maxTies > 1)
                tiedMaxParticles++;

            if (minTies > 1)
                tiedMinParticles++;

            c++;
        }

        for (j = 0; j < nbinsp; j++)
            totalPlength[j] = totalPlength[j] + pLengthx[j];

        showProgress(i + 1, nPart);
    }

    selectImage(workID);
    close();
    selectImage(sourceID);
    setBatchMode(false);

    nAxes = c;

    if (nAxes == 0)
        exit(
            "Particles were detected, but their outlines produced " +
            "no positive projection widths."
        );

    maxPLPart = Array.slice(maxPLPart, 0, nAxes);
    maxdeltapPL = Array.slice(maxdeltapPL, 0, nAxes);
    sparPL = Array.slice(sparPL, 0, nAxes);
    spardeltaPL = Array.slice(spardeltaPL, 0, nAxes);

    print("Recorded particle axes: " + nAxes);

    if (tiedMaxParticles > 0 || tiedMinParticles > 0) {
        print(
            "Caution: tied sampled extrema in " +
            tiedMaxParticles + " maximum-width and " +
            tiedMinParticles + " minimum-width searches."
        );
        print(
            "First tied direction retained; symmetric particles " +
            "may not have a uniquely defined axis."
        );
    }

    // ============================================================
    // 5. unbinned statistics, in the same corrected coordinates
    // ============================================================

    ciSUR = axialClusterCI(surfC, surfS, surfW);
    ciPAR = axialObservationCI(maxdeltapPL, maxPLPart);
    ciSPA = axialObservationCI(spardeltaPL, sparPL);

    printAxialCI("surfaces", ciSUR);
    printAxialCI("particles, longest axes", ciPAR);
    printAxialCI("particles, perp. shortest axes", ciSPA);

    // ============================================================
    // 6. PAROR / SPAROR histograms
    // ============================================================

    histPAR = newArray(nbinsp);
    histSPA = newArray(nbinsp);

    for (i = 0; i < nAxes; i++) {

        binpos = axialBin(maxdeltapPL[i], nbinsp);
        histPAR[binpos] = histPAR[binpos] + maxPLPart[i];

        binpos = axialBin(spardeltaPL[i], nbinsp);
        histSPA[binpos] = histSPA[binpos] + sparPL[i];
    }

    rosed = normalizePeak(histSUR, "SURFOR histogram");
    rosedPAR = normalizePeak(histPAR, "PAROR histogram");
    rosedSPA = normalizePeak(histSPA, "SPAROR histogram");

    xproj = normalizePeak(xproj, "SURFOR projection function");
    totalPlength = normalizePeak(
        totalPlength, "PAROR projection function"
    );

    // ============================================================
    // 7. Projection functions
    // ============================================================

    xproj_plot = newArray(nbins + 1);
    deltas_plot = newArray(nbins + 1);

    for (j = 0; j <= nbins; j++) {
        deltas_plot[j] = j * 180 / nbins;
        xproj_plot[j] = xproj[j % nbins];
    }

    Plot.create(
        "segment_projection_function",
        "rotation parameter (degrees)",
        "relative projection length"
    );
    Plot.setFrameSize(512, 512);
    Plot.setLimits(0, 180, 0, 1);
    Plot.setColor("black");
    Plot.setLineWidth(2);
    Plot.add("line", deltas_plot, xproj_plot);
    Plot.show();

    // totalPlength is indexed by direction phi.
    // For rotation alpha, evaluate at phi = -alpha modulo PI.
    // This matches the SURFOR formula above.
    paror_plot = newArray(nbinsp + 1);
    deltap_plot = newArray(nbinsp + 1);

    for (j = 0; j <= nbinsp; j++) {
        deltap_plot[j] = j * 180 / nbinsp;
        reverseIndex = (nbinsp - j) % nbinsp;
        paror_plot[j] = totalPlength[reverseIndex];
    }

    Plot.create(
        "particle_projection_function",
        "rotation parameter (degrees)",
        "relative projection length"
    );
    Plot.setFrameSize(512, 512);
    Plot.setLimits(0, 180, 0, 1);
    Plot.setColor("black");
    Plot.setLineWidth(2);
    Plot.add("line", deltap_plot, paror_plot);
    Plot.show();

    // ============================================================
    // 8. rose plots
    // ============================================================

    // No additional reflection here:
    // angles already use x rightward and y upward.
    xp0 = roseCoordinates(rosed, 0);
    yp0 = roseCoordinates(rosed, 1);

    xp0PAR = roseCoordinates(rosedPAR, 0);
    yp0PAR = roseCoordinates(rosedPAR, 1);

    xp0SPA = roseCoordinates(rosedSPA, 0);
    yp0SPA = roseCoordinates(rosedSPA, 1);

    showRose(
        "SURFOR rose diagram (length weighted)",
        xp0, yp0, ciSUR
    );

    showRose(
        "PAROR rose diagram (length weighted)",
        xp0PAR, yp0PAR, ciPAR
    );

    showRose(
        "SPAROR rose diagram (length weighted)",
        xp0SPA, yp0SPA, ciSPA
    );

    // ============================================================
    // 9. characteristic shape, using corrected SURFOR directions 
    // ============================================================

    xcsh = newArray(2 * nbins + 1);
    ycsh = newArray(2 * nbins + 1);

    for (j = 0; j < 2 * nbins; j++) {

        b = j % nbins;
        angle = (b + 0.5) * PI / nbins;

        directionSign = 1;
        if (j >= nbins)
            directionSign = -1;

        xcsh[j + 1] = xcsh[j] +
            directionSign * rosed[b] * cos(angle);

        ycsh[j + 1] = ycsh[j] +
            directionSign * rosed[b] * sin(angle);
    }

    xcsh[2 * nbins] = xcsh[0];
    ycsh[2 * nbins] = ycsh[0];

    Array.getStatistics(xcsh, xmin, xmax);
    Array.getStatistics(ycsh, ymin, ymax);

    centerX = 0.5 * (xmin + xmax);
    centerY = 0.5 * (ymin + ymax);

    shapeScale = maxOf(
        0.5 * (xmax - xmin),
        0.5 * (ymax - ymin)
    );

    if (shapeScale <= 0)
        exit("The characteristic shape has zero extent.");

    for (j = 0; j < xcsh.length; j++) {
        xcsh[j] = (xcsh[j] - centerX) / shapeScale;
        ycsh[j] = (ycsh[j] - centerY) / shapeScale;
    }

    Plot.create("characteristic shape", "", "");
    Plot.setFrameSize(512, 512);
    Plot.setLimits(-1.1, 1.1, -1.1, 1.1);
    Plot.setColor("black");
    Plot.setLineWidth(2);
    Plot.add("line", xcsh, ycsh);
    Plot.show();

    // ============================================================
    // 10. export to results / log
    // ============================================================

    run("Clear Results");

    for (j = 0; j < deltas_plot.length; j++) {
        setResult("pAngle_surf", j, deltas_plot[j]);
        setResult("pLength_surf", j, xproj_plot[j]);
    }

    for (j = 0; j < deltap_plot.length; j++) {
        setResult("pAngle_par", j, deltap_plot[j]);
        setResult("pLength_par", j, paror_plot[j]);
    }

    for (j = 0; j < xcsh.length; j++) {
        setResult("cShape_x", j, xcsh[j]);
        setResult("cShape_y", j, ycsh[j]);
    }

    exportRose("surf", xp0, yp0);
    exportRose("par", xp0PAR, yp0PAR);
    exportRose("spa", xp0SPA, yp0SPA);

    // Histogram entries without the drawing-origin separators.
    for (j = 0; j < nbins; j++) {
        setResult("binCenter_surf_deg", j, (j + 0.5) * 180 / nbins);
        setResult("binWeight_surf", j, histSUR[j]);
        setResult("binRelative_surf", j, rosed[j]);
    }

    for (j = 0; j < nbinsp; j++) {
        setResult(
            "binCenter_par_spa_deg", j,
            (j + 0.5) * 180 / nbinsp
        );
        setResult("binWeight_par", j, histPAR[j]);
        setResult("binRelative_par", j, rosedPAR[j]);
        setResult("binWeight_spa", j, histSPA[j]);
        setResult("binRelative_spa", j, rosedSPA[j]);
    }

    // Particle direction in corrected analysis coordinates.
    for (j = 0; j < nAxes; j++) {
        setResult("axis_par_deg", j, maxdeltapPL[j] * 180 / PI);
        setResult("axisWeight_par", j, maxPLPart[j]);
        setResult("axis_spa_deg", j, spardeltaPL[j] * 180 / PI);
        setResult("axisWeight_spa", j, sparPL[j]);
    }

    exportAxialStats(0, "SURFOR", ciSUR);
    exportAxialStats(1, "PAROR", ciPAR);
    exportAxialStats(2, "SPAROR", ciSPA);

    // All data has now been written and the table has its final height.
    // Clear only unused trailing cells; preserve all actual data,
    // including legitimate zeros and internal zero placeholders.
    outputRows = nResults;

    clearResultsTail(
        "pAngle_surf,pLength_surf",
        deltas_plot.length, outputRows
    );

    clearResultsTail(
        "pAngle_par,pLength_par",
        deltap_plot.length, outputRows
    );

    clearResultsTail("cShape_x", xcsh.length, outputRows);
    clearResultsTail("cShape_y", ycsh.length, outputRows);

    clearResultsTail(
        "rose_x_surf,rose_y_surf,rho_surf,azi_surf",
        xp0.length, outputRows
    );

    clearResultsTail(
        "rose_x_par,rose_y_par,rho_par,azi_par",
        xp0PAR.length, outputRows
    );

    clearResultsTail(
        "rose_x_spa,rose_y_spa,rho_spa,azi_spa",
        xp0SPA.length, outputRows
    );

    clearResultsTail(
        "binCenter_surf_deg,binWeight_surf,binRelative_surf",
        nbins, outputRows
    );

    clearResultsTail(
        "binCenter_par_spa_deg,binWeight_par,binRelative_par," +
        "binWeight_spa,binRelative_spa",
        nbinsp, outputRows
    );

    clearResultsTail(
        "axis_par_deg,axisWeight_par,axis_spa_deg,axisWeight_spa",
        nAxes, outputRows
    );

    clearResultsTail(
        "Stat_method,Stat_particles,Stat_R," +
        "Stat_lambda_min,Stat_lambda_max,Stat_mean_deg," +
        "Stat_CI95_halfwidth_deg,Stat_SE_deg",
        3, outputRows
    );

    //-------------------------------------------------------
    // Direct geometric symmetry of the characteristic shape.
    // 256 = raster resolution; use 512 to check convergence.
    // using something larger, things become quite slow
    exportCShapeReflectionAsymmetry(xcsh, ycsh, 256);

    //-------------------------------------------------------
    // add info on the projection function
    
    exportProjectionExtrema(
        xproj_plot,
        deltas_plot,
        "SURFOR"
    );

    exportProjectionExtrema(
        paror_plot,
        deltap_plot,
        "PAROR"
    );
    
    
    
    
    updateResults();
    selectWindow("Results");


    print("");
    print("Done.");
}


// ================================================================
// functions
// ================================================================

function checkedHalfCircleBins(widthDegrees) {

    if (isNaN(widthDegrees) ||
        widthDegrees <= 0 ||
        widthDegrees > 180)
        exit("Angular width must be greater than 0 and at most 180 degrees.");

    count = 180 / widthDegrees;
    roundedCount = round(count);

    if (abs(count - roundedCount) > 1e-8)
        exit("Angular width must divide 180 degrees evenly.");

    return roundedCount;
}


function wrapAxial(angle) {
    wrapped = angle - PI * floor(angle / PI);
    return wrapped;
}


function axialBin(angle, numberOfBins) {

    wrapped = wrapAxial(angle);
    index = floor(wrapped * numberOfBins / PI);

    if (index < 0)
        index = 0;

    if (index >= numberOfBins)
        index = numberOfBins - 1;

    return index;
}


function projectionWidth(x, y, angle) {

    ca = cos(angle);
    sa = sin(angle);

    value = ca * x[0] + sa * y[0];
    minimum = value;
    maximum = value;

    for (k = 1; k < x.length; k++) {

        value = ca * x[k] + sa * y[k];

        if (value < minimum)
            minimum = value;

        if (value > maximum)
            maximum = value;
    }

    width = maximum - minimum;
    return width;
}


function normalizePeak(values, description) {

    Array.getStatistics(values, minimum, maximum);

    if (isNaN(maximum) || maximum <= 0)
        exit("Cannot normalize " + description + ": no positive maximum.");

    normalized = Array.copy(values);

    for (k = 0; k < normalized.length; k++)
        normalized[k] = normalized[k] / maximum;

    return normalized;
}


function roseCoordinates(histogram, component) {

    numberOfBins = histogram.length;

    // Origin -> endpoint -> origin for each spoke, then its opposite.
    coordinates = newArray(4 * numberOfBins + 1);

    for (b = 0; b < numberOfBins; b++) {

        angle = (b + 0.5) * PI / numberOfBins;

        if (component == 0)
            value = histogram[b] * cos(angle);
        else
            value = histogram[b] * sin(angle);

        coordinates[2 * b + 1] = value;
        coordinates[2 * numberOfBins + 2 * b + 1] = -value;
    }

    return coordinates;
}


function showRose(title, roseX, roseY, stats) {

    circleX = newArray(361);
    circleY = newArray(361);

    for (k = 0; k <= 360; k++) {
        circleX[k] = cos(k * PI / 180);
        circleY[k] = sin(k * PI / 180);
    }

    Plot.create(title, "", "");
    Plot.setFrameSize(512, 512);
    Plot.setLimits(-1.12, 1.12, -1.12, 1.12);
    Plot.setColor("black");
    Plot.setLineWidth(2);
    Plot.add("line", roseX, roseY);
    Plot.add("line", circleX, circleY);

    if (showMeanAndCI) {
    addAxialCIToPlot(stats);
    }
    Plot.show();
}


function exportRose(suffix, roseX, roseY) {

    for (k = 0; k < roseX.length; k++) {

        radius = sqrt(
            roseX[k] * roseX[k] +
            roseY[k] * roseY[k]
        );

        // Origin separators have no defined angle.
        // Export zero as the pipeline-compatible placeholder.
        azimuth = 0;

        if (radius > 0)
            azimuth = atan2(roseY[k], roseX[k]) * 180 / PI;

        setResult("rose_x_" + suffix, k, roseX[k]);
        setResult("rose_y_" + suffix, k, roseY[k]);
        setResult("rho_" + suffix, k, radius);
        setResult("azi_" + suffix, k, azimuth);
    }
}



/*
one independent observation per particle for PAROR and SPAROR.
Store an array-valued function result before returning it.
*/

function axialObservationCI(angles, weights) {

    if (angles.length != weights.length)
        exit("Direction and weight arrays must have equal lengths.");

    obsC = newArray(angles.length);
    obsS = newArray(angles.length);
    obsW = newArray(angles.length);

    for (j = 0; j < angles.length; j++) {

        if (isNaN(weights[j]) || weights[j] < 0)
            exit("Direction weights must be nonnegative and not NaN.");

        if (isNaN(angles[j]))
            exit("A direction angle is invalid.");

        obsC[j] = weights[j] * cos(2 * angles[j]);
        obsS[j] = weights[j] * sin(2 * angles[j]);
        obsW[j] = weights[j];
    }

    observationStats = axialClusterCI(obsC, obsS, obsW);
    return observationStats;
}


/*
Particle-clustered delta-method approximation.

Returns:
  [meanAngle, R, halfWidth95, SE, positiveWeightParticleCount]

meanAngle = -1: undefined mean.
halfWidth95 = -1: no usable local interval.
*/
function axialClusterCI(clusterC, clusterS, clusterW) {

    if (clusterC.length != clusterW.length ||
        clusterS.length != clusterW.length)
        exit("Cluster arrays must have equal lengths.");

    totalC = 0;
    totalS = 0;
    totalW = 0;
    m = 0;

    for (j = 0; j < clusterW.length; j++) {

        if (clusterW[j] > 0) {
            totalC = totalC + clusterC[j];
            totalS = totalS + clusterS[j];
            totalW = totalW + clusterW[j];
            m++;
        }
    }

    if (totalW <= 0) {
        statsOut = newArray(-1, 0, -1, -1, m);
        return statsOut;
    }

    magnitude = sqrt(totalC * totalC + totalS * totalS);
    R = magnitude / totalW;

    if (R > 1)
        R = 1;

    if (R <= 1e-12) {
        statsOut = newArray(-1, R, -1, -1, m);
        return statsOut;
    }

    meanAngle = wrapAxial(0.5 * atan2(totalS, totalC));

    if (m < 2) {
        statsOut = newArray(meanAngle, R, -1, -1, m);
        return statsOut;
    }

    sumQ2 = 0;

    for (j = 0; j < clusterW.length; j++) {

        if (clusterW[j] > 0) {

            q = clusterS[j] * cos(2 * meanAngle) -
                clusterC[j] * sin(2 * meanAngle);

            sumQ2 = sumQ2 + q * q;
        }
    }

    SE = sqrt((m / (m - 1)) * sumQ2) / (2 * magnitude);
    halfWidth = 1.95996398454 * SE;

    if (halfWidth >= PI / 2) {
        statsOut = newArray(meanAngle, R, -1, SE, m);
        return statsOut;
    }

    statsOut = newArray(meanAngle, R, halfWidth, SE, m);
    return statsOut;
}


function printAxialCI(label, stats) {

    print("------------------------------------");
    print("------ " + label + ": unbinned axial statistics ------");
    print("Positive-weight particles: " + d2s(stats[4], 0));
    print("Axial resultant length R: " + d2s(stats[1], 6));

    if (stats[4] > 0) {
        print(
            "Normalized minimum eigenvalue: " +
            d2s(0.5 * (1 - stats[1]), 6)
        );
        print(
            "Normalized maximum eigenvalue: " +
            d2s(0.5 * (1 + stats[1]), 6)
        );
    }

    if (stats[0] < 0) {
        print("Mean axis undefined; no confidence interval.");
    } else {

        print("Mean axis: " + d2s(stats[0] * 180 / PI, 3) + " deg");

        if (stats[2] < 0) {
            print("No usable local 95% confidence interval.");
        } else {
            print(
                "Approximate 95% CI: mean +/- " +
                d2s(stats[2] * 180 / PI, 3) +
                " deg, modulo 180 deg"
            );
        }
    }

    print("CI assumes independent particles.");

    if (stats[4] < 30)
        print(
            "Caution: few particles; the large-sample approximation " +
            "may be inaccurate."
        );

    print(
        "Small resultant length, multimodal distribution, and unequal " +
        "weights make the interval unreliable!"
    );
}


function exportAxialStats(row, label, stats) {

    // Export placeholders only; the underlying statistics and
    // plots are unchanged. Zero does not imply a defined estimate.
    meanDegrees = 0;
    halfWidthDegrees = 0;
    seDegrees = 0;
    lambdaMin = 0;
    lambdaMax = 0;

    if (stats[0] >= 0)
        meanDegrees = stats[0] * 180 / PI;

    if (stats[2] >= 0)
        halfWidthDegrees = stats[2] * 180 / PI;

    if (stats[3] >= 0)
        seDegrees = stats[3] * 180 / PI;

    if (stats[4] > 0) {
        lambdaMin = 0.5 * (1 - stats[1]);
        lambdaMax = 0.5 * (1 + stats[1]);
    }

    setResult("Stat_method", row, label);
    setResult("Stat_particles", row, stats[4]);
    setResult("Stat_R", row, stats[1]);
    setResult("Stat_lambda_min", row, lambdaMin);
    setResult("Stat_lambda_max", row, lambdaMax);
    setResult("Stat_mean_deg", row, meanDegrees);
    setResult("Stat_CI95_halfwidth_deg", row, halfWidthDegrees);
    setResult("Stat_SE_deg", row, seDegrees);
}



function addAxialCIToPlot(stats) {  

    Plot.setLimits(-1.12, 1.12, -1.12, 1.12);

    if (stats[0] >= 0) {

        meanAngle = stats[0];

        markerX = newArray(2);
        markerY = newArray(2);

        markerX[0] = cos(meanAngle);
        markerY[0] = sin(meanAngle);
        markerX[1] = -markerX[0];
        markerY[1] = -markerY[0];

        Plot.setColor("red");
        Plot.setLineWidth(3);
        Plot.add("circles", markerX, markerY);

        if (stats[2] >= 0) {

            halfWidth = stats[2];
            nArcPoints = 101;
            arcRadius = 1.04;

            arcX = newArray(nArcPoints);
            arcY = newArray(nArcPoints);

            for (side = 0; side < 2; side++) {

                for (p = 0; p < nArcPoints; p++) {

                    angle = meanAngle - halfWidth +
                        2 * halfWidth * p / (nArcPoints - 1) +
                        side * PI;

                    arcX[p] = arcRadius * cos(angle);
                    arcY[p] = arcRadius * sin(angle);
                }

                Plot.add("line", arcX, arcY);
            }
        }
    }

    Plot.setColor("black");
    Plot.setLineWidth(2);
}

function exportCShapeReflectionAsymmetry(x, y, resolution) {

    n = x.length;

    if (n < 3 || y.length != n)
        exit("cShape symmetry requires matching polygon coordinate arrays.");

    for (i = 0; i < n; i++) {
        if (isNaN(x[i]) || isNaN(y[i]))
            exit("cShape polygon contains invalid coordinates.");
    }

    resolution = round(resolution);

    if (resolution < 64)
        exit("Use a cShape symmetry resolution of at least 64.");

    // ---------------------------------------------------------
    // Area centroid of the polygon.
    // Works with either clockwise or counterclockwise vertices.
    // ---------------------------------------------------------
    twiceArea = 0;
    centroidX = 0;
    centroidY = 0;

    for (i = 0; i < n; i++) {

        j = (i + 1) % n;

        cross = x[i] * y[j] - x[j] * y[i];

        twiceArea += cross;
        centroidX += (x[i] + x[j]) * cross;
        centroidY += (y[i] + y[j]) * cross;
    }

    if (twiceArea == 0)
        exit("cShape polygon has zero signed area.");

    centroidX /= 3 * twiceArea;
    centroidY /= 3 * twiceArea;

    // ---------------------------------------------------------
    // Scale to a square grid containing the shape and all its
    // reflections about axes through the centroid.
    // ---------------------------------------------------------
    radius = 0;

    for (i = 0; i < n; i++) {

        dx = x[i] - centroidX;
        dy = y[i] - centroidY;

        distance = sqrt(dx * dx + dy * dy);

        if (distance > radius)
            radius = distance;
    }

    if (radius == 0)
        exit("cShape polygon has zero extent.");

    pixelSize = 2 * radius / (resolution - 4);
    halfGrid = resolution / 2;

    gx = newArray(n);
    gy = newArray(n);

    for (i = 0; i < n; i++) {
        gx[i] = (x[i] - centroidX) / pixelSize;
        gy[i] = (y[i] - centroidY) / pixelSize;
    }

    // ---------------------------------------------------------
    // Rasterize by scanline intersections.
    // Coordinates retain the input convention: x right, y up.
    // No ImageJ image or ROI is created.
    // ---------------------------------------------------------
    mask = newArray(resolution * resolution);
    insidePixels = newArray(resolution * resolution);
    insideCount = 0;

    for (row = 0; row < resolution; row++) {

        scanY = row + 0.5 - halfGrid;

        intersections = newArray(n);

        // Unused entries sort after all actual intersections.
        for (i = 0; i < n; i++)
            intersections[i] = 1e30;

        crossingCount = 0;

        for (i = 0; i < n; i++) {

            j = (i + 1) % n;

            // Half-open rule avoids counting a vertex twice.
            crosses = 0;

            if (gy[i] <= scanY && gy[j] > scanY)
                crosses = 1;

            if (gy[j] <= scanY && gy[i] > scanY)
                crosses = 1;

            if (crosses) {

                intersections[crossingCount] =
                    gx[i] + (scanY - gy[i])
                    * (gx[j] - gx[i]) / (gy[j] - gy[i]);

                crossingCount++;
            }
        }

        if (crossingCount % 2 != 0)
            exit("Could not rasterize cShape polygon.");

        Array.sort(intersections);

        for (p = 0; p < crossingCount; p += 2) {

            leftEdge = intersections[p] + halfGrid - 0.5;
            rightEdge = intersections[p + 1] + halfGrid - 0.5;

            firstCol = -floor(-leftEdge);
            lastCol = -floor(-rightEdge) - 1;

            if (firstCol < 0)
                firstCol = 0;

            if (lastCol >= resolution)
                lastCol = resolution - 1;

            for (col = firstCol; col <= lastCol; col++) {

                index = row * resolution + col;

                if (mask[index] == 0) {
                    mask[index] = 1;
                    insidePixels[insideCount] = index;
                    insideCount++;
                }
            }
        }
    }

    if (insideCount == 0)
        exit("Rasterized cShape is empty; increase resolution.");

    // ---------------------------------------------------------
    // Coarse search over 90 degrees.
    // This uses the central symmetry of the constructed cShape:
    // perpendicular reflection axes are equivalent.
    // ---------------------------------------------------------
    bestScore = 2;
    bestAxis = 0;

    for (a = 0; a < 90; a++) {

        score = cShapeRasterReflectionScore(
            mask, insidePixels, insideCount, resolution, a
        );

        if (score < bestScore) {
            bestScore = score;
            bestAxis = a;
        }
    }

    // Refine around the best coarse axis in 0.1-degree steps.
    coarseAxis = bestAxis;

    for (s = -10; s <= 10; s++) {

        angle = coarseAxis + s * 0.1;
        angle = ((angle % 90) + 90) % 90;

        score = cShapeRasterReflectionScore(
            mask, insidePixels, insideCount, resolution, angle
        );

        if (score < bestScore) {
            bestScore = score;
            bestAxis = angle;
        }
    }

    // ---------------------------------------------------------
    // Export summary values to row 0.
    // ---------------------------------------------------------
    scoreColumn = "cShape_ortho_asymmetry";
    //axisColumn = "cShape_mirror_axis_deg";

    setResult(scoreColumn, 0, bestScore);
    //setResult(axisColumn, 0, bestAxis);
    outputRows = nResults;

    for (r = 1; r < outputRows; r++) {
        setResult(scoreColumn, r, "");
        //setResult(axisColumn, r, "");
    }
    // just write to the log
    
    print("------------------------------------");
    print("cShape geometric reflection symmetry");
    print("Minimum area mismatch: " + d2s(bestScore, 6));
    print("Nonoverlapping area: " + d2s(100 * bestScore, 3) + "%");
    print("Best mirror-axis pair: "
        + d2s(bestAxis, 2) + " / "
        + d2s(bestAxis + 90, 2) + " deg");
    print("Raster resolution: "
        + resolution + " x " + resolution);
    print("Axis search: 1 deg coarse; 0.1 deg local refinement.");
    print("------------------------------------");

    //updateResults();
}


function cShapeRasterReflectionScore(
    mask, insidePixels, insideCount, resolution, angleDeg
) {

    halfGrid = resolution / 2;

    // Reflection about an axis at angle phi:
    // x' = cos(2phi)*x + sin(2phi)*y
    // y' = sin(2phi)*x - cos(2phi)*y
    twiceAngle = 2 * angleDeg * PI / 180;

    c = cos(twiceAngle);
    s = sin(twiceAngle);

    outsideCount = 0;

    for (q = 0; q < insideCount; q++) {

        index = insidePixels[q];

        row = floor(index / resolution);
        col = index - row * resolution;

        px = col + 0.5 - halfGrid;
        py = row + 0.5 - halfGrid;

        reflectedX = c * px + s * py;
        reflectedY = s * px - c * py;

        reflectedCol = floor(reflectedX + halfGrid);
        reflectedRow = floor(reflectedY + halfGrid);

        if (reflectedCol < 0 || reflectedCol >= resolution ||
            reflectedRow < 0 || reflectedRow >= resolution) {

            outsideCount++;

        } else {

            reflectedIndex =
                reflectedRow * resolution + reflectedCol;

            if (mask[reflectedIndex] == 0)
                outsideCount++;
        }
    }

    return outsideCount / insideCount;
}

function exportProjectionExtrema(lengths, anglesDeg, prefix) {

    n = lengths.length;

    if (n == 0 || anglesDeg.length != n)
        exit(prefix + ": projection lengths and angles must have matching, nonempty arrays.");

    minLength = lengths[0];
    maxLength = lengths[0];
    minAngle = anglesDeg[0];
    maxAngle = anglesDeg[0];

    for (i = 0; i < n; i++) {

        if (isNaN(lengths[i]) || isNaN(anglesDeg[i]))
            exit(prefix + ": invalid projection length or angle.");

        if (lengths[i] < minLength) {
            minLength = lengths[i];
            minAngle = anglesDeg[i];
        }

        if (lengths[i] > maxLength) {
            maxLength = lengths[i];
            maxAngle = anglesDeg[i];
        }
    }

    // Log window
    print("------------------------------------");
    // Log window
    print(prefix + " minimum projection length: " + d2s(minLength, 6) + " at: " + d2s(minAngle, 3) + " deg");
    print(prefix + " maximum projection length: " + d2s(maxLength, 6) + " at: " + d2s(maxAngle, 3) + " deg");

    print("------------------------------------");

    // Results table: summary values in row 0
    minLengthCol = prefix + "_projection_min";
    minAngleCol = prefix + "_projection_min_deg";
    maxLengthCol = prefix + "_projection_max";
    maxAngleCol = prefix + "_projection_max_deg";

    setResult(minLengthCol, 0, minLength);
    setResult(minAngleCol, 0, minAngle);
    setResult(maxLengthCol, 0, maxLength);
    setResult(maxAngleCol, 0, maxAngle);

    // Leave remaining rows blank in these summary columns.
    outputRows = nResults;

    for (r = 1; r < outputRows; r++) {
        setResult(minLengthCol, r, "");
        setResult(minAngleCol, r, "");
        setResult(maxLengthCol, r, "");
        setResult(maxAngleCol, r, "");
    }

    updateResults();
}







function clearResultsTail(columnList, firstUnusedRow, totalRows) {

    columnNames = split(columnList, ",");

    for (columnIndex = 0; columnIndex < columnNames.length; columnIndex++) {

        columnName = columnNames[columnIndex];

        for (tailRow = firstUnusedRow; tailRow < totalRows; tailRow++)
            setResult(columnName, tailRow, "");
    }
}


function stopSparfor(workID, sourceID, message) {

    selectImage(workID);
    close();

    selectImage(sourceID);
    setBatchMode(false);

    exit(message);
}





