/*
 * Analyze Structure Tensor output
 * macro cummulating the output of orientationJ (via update Sites http://sites.imagej.net/BIG-EPFL)
 * into a polar histogram, add some statistics 
 *
 * Input:
 *   grayscale images for energy, coherency and direction (orientation in orientationJ wording)
 *   Energy and coherency are assumed to be scaled to [0,1].
 *
 * Direction convention:
 *   0 = East / horizontal
 *   Positive angles = counterclockwise ! this is due to orientationJ convention, 
 *  								     not a truely right handed image coordinates!
 *   
 *   Axial data: theta and theta + 180 degrees are equivalent.
 *
 * Output:
 *   polar histogram / rose plot 
 *   bin/histogram table 
 *   statistics
 *
 * TODO: linearize histogram evaluation
 */

macro "Analyze Structure Tensor [a]" {

    titles = getList("image.titles");

    if (titles.length < 1)
        exit("Open the energy, coherency and direction images first.");

    defaultEnergy = titles[0];
    defaultCoherency = titles[0];
    defaultDirection = titles[0];

    if (titles.length > 1)
        defaultCoherency = titles[1];
    if (titles.length > 2)
        defaultDirection = titles[2];

    weightModes = newArray(
        "None: pixel counts",
        "Energy",
        "Coherency",
        "Another open image"
    );

    angleUnits = newArray("Radians", "Degrees");

    Dialog.create("Structure tensor orientation analysis");

    Dialog.addMessage(
        "Select co-registered grayscale images.\n" +
        "For stacks, only the current plane of each image is analyzed."
    );

    Dialog.addChoice("Energy image:", titles, defaultEnergy);
    Dialog.addChoice("Coherency image:", titles, defaultCoherency);
    Dialog.addChoice("Direction image:", titles, defaultDirection);
    Dialog.addChoice("Direction units:", angleUnits, "Radians");

    Dialog.addNumber("Minimum energy:", 0.1);
    Dialog.addNumber("Minimum coherency:", 0.05);
    Dialog.addNumber("Bins per half-circle:", 36);

    Dialog.addChoice("Weighting:", weightModes, weightModes[0]);
    Dialog.addChoice("Weight image, if selected:", titles, titles[0]);

    Dialog.addCheckbox("Show axial histogram table", true);

    Dialog.addMessage(
        "Keep pixels with energy >= minimum AND coherency >= minimum.\n" +
        "36 bins per half-circle gives 5-degree bins and 72 spokes."
    );

    Dialog.show();

    energyTitle = Dialog.getChoice();
    coherencyTitle = Dialog.getChoice();
    directionTitle = Dialog.getChoice();
    units = Dialog.getChoice();

    elim = Dialog.getNumber();
    clim = Dialog.getNumber();
    bins = Dialog.getNumber();

    weightMode = Dialog.getChoice();
    weightTitle = Dialog.getChoice();
    showTable = Dialog.getCheckbox();

    // -------------------------------------------------------------
    // Validate settings.
    // -------------------------------------------------------------

    if (!finiteValue(elim) || elim < 0 || elim > 1)
        exit("Minimum energy must be between 0 and 1.");

    if (!finiteValue(clim) || clim < 0 || clim > 1)
        exit("Minimum coherency must be between 0 and 1.");

    if (!finiteValue(bins) || bins < 1 || bins != floor(bins))
        exit("The number of bins must be a positive integer.");

    selectWindow(energyTitle);
    imageWidth = getWidth();
    imageHeight = getHeight();

    // Read each selected plane once into a flat array.
    energy = readPlane(energyTitle, imageWidth, imageHeight);
    coherency = readPlane(coherencyTitle, imageWidth, imageHeight);
    direction = readPlane(directionTitle, imageWidth, imageHeight);

    // Only read an additional image when needed.
    customWeights = newArray(1);
    if (weightMode == "Another open image")
        customWeights = readPlane(
            weightTitle, imageWidth, imageHeight
        );

    histogram = newArray(bins);

    nPixels = energy.length;
    nValid = 0;
    nPositiveWeight = 0;

    totalWeight = 0;
    sumCos2 = 0;
    sumSin2 = 0;

    angleFactor = 1;
    if (units == "Degrees")
        angleFactor = PI / 180;

    showStatus("Analyzing retained orientations...");

    // -------------------------------------------------------------
    // Mask, accumulate histogram, and calculate axial moments.
    // -------------------------------------------------------------

    for (i = 0; i < nPixels; i++) {

        e = energy[i];
        c = coherency[i];
        theta = direction[i];

        if (finiteValue(e) &&
            finiteValue(c) &&
            finiteValue(theta)) {

            if (e >= elim && c >= clim) {

                weight = 1;

                if (weightMode == "Energy")
                    weight = e;

                if (weightMode == "Coherency")
                    weight = c;

                if (weightMode == "Another open image")
                    weight = customWeights[i];

                if (finiteValue(weight)) {

                    if (weight < 0)
                        exit(
                            "A retained pixel has a negative weight.\n" +
                            "Weights must be nonnegative."
                        );

                    nValid++;

                    if (weight > 0)
                        nPositiveWeight++;

                    theta = theta * angleFactor;

                    // Wrap axial orientations into [0, PI).
                    theta = theta - PI * floor(theta / PI);

                    binIndex = floor(theta * bins / PI);

                    // Protect against floating-point endpoint rounding.
                    if (binIndex >= bins)
                        binIndex = bins - 1;
                    if (binIndex < 0)
                        binIndex = 0;

                    histogram[binIndex] =
                        histogram[binIndex] + weight;

                    totalWeight = totalWeight + weight;

                    // Doubled angles handle antipodal equivalence.
                    sumCos2 = sumCos2 + weight * cos(2 * theta);
                    sumSin2 = sumSin2 + weight * sin(2 * theta);
                }
            }
        }
    }

    if (nValid == 0)
        exit("No pixels remain after thresholding and validity checks.");

    if (!finiteValue(totalWeight) || totalWeight <= 0)
        exit("Retained weights must have a finite, positive sum.");

    meanCos2 = sumCos2 / totalWeight;
    meanSin2 = sumSin2 / totalWeight;

    resultant = sqrt(
        meanCos2 * meanCos2 + meanSin2 * meanSin2
    );

    // Protect against numerical rounding.
    if (resultant > 1)
        resultant = 1;

    /*
     * Weighted orientation tensor:
     *
     * Mxx = sum(w*cos(theta)^2) / sum(w)
     * Myy = sum(w*sin(theta)^2) / sum(w)
     * Mxy = sum(w*cos(theta)*sin(theta)) / sum(w)
     *
     * Equivalently:
     */
    Mxx = 0.5 * (1 + meanCos2);
    Myy = 0.5 * (1 - meanCos2);
    Mxy = 0.5 * meanSin2;

    eigenMin = 0.5 * (1 - resultant);
    eigenMax = 0.5 * (1 + resultant);

    meanText = "undefined";

    if (resultant > 1e-12) {
        meanDirection = 0.5 * atan2(meanSin2, meanCos2);
        if (meanDirection < 0) {
			meanDirection = meanDirection + PI;
        }
        meanDegrees = meanDirection * 180 / PI;
        meanText = d2s(meanDegrees, 2) + " deg (modulo 180)";
    }

    maxBin = 0;
    for (b = 0; b < bins; b++) {
        if (histogram[b] > maxBin)
            maxBin = histogram[b];
    }

    // -------------------------------------------------------------
    // Draw the polar histogram.
    // -------------------------------------------------------------

    canvasWidth = 1000;
    canvasHeight = 1000;

    centerX = 500;
    centerY = 455;
    radius = 325;

    newImage(
        "Structure tensor - polar histogram",
        "RGB white",
        canvasWidth,
        canvasHeight,
        1
    );

    plotID = getImageID();

    setColor(0, 0, 0);
    setFont("SansSerif", 20, "bold");
    drawString("polar histogram (axial)", 35, 35);

    setFont("SansSerif", 14);
    drawString(
        "E >= " + d2s(elim, 3) +
        "    C >= " + d2s(clim, 3) +
        "    Retained pixels: " + d2s(nValid, 0),
        35, 62
    );

    drawString(
        "Weighting: " + weightMode +
        "    Bin width: " + d2s(180 / bins, 2) + " deg",
        35, 84
    );

    // Concentric radial reference circles.
    setLineWidth(1);
    setColor(210, 210, 210);

    for (k = 1; k <= 4; k++) {
        r = radius * k / 4;
        drawOval(
            centerX - r,
            centerY - r,
            2 * r,
            2 * r
        );
    }

    // Reference axes every 45 degrees.
    setColor(225, 225, 225);

    for (k = 0; k < 8; k++) {
        phi = k * PI / 4;

        drawLine(
            centerX,
            centerY,
            centerX + radius * cos(phi),
            centerY - radius * sin(phi)
        );
    }

    // Each original axial bin appears at theta and theta + PI.
    setColor(10, 10, 10);
    setLineWidth(4);

    for (b = 0; b < bins; b++) {

        theta = (b + 0.5) * PI / bins;
        spokeLength = radius * histogram[b] / maxBin;

        dx = spokeLength * cos(theta);
        dy = spokeLength * sin(theta);

        // Image coordinates increase downward, hence -dy.
        drawLine(
            centerX, centerY,
            centerX + dx, centerY - dy
        );

        drawLine(
            centerX, centerY,
            centerX - dx, centerY + dy
        );
    }

	// Mark the axial mean direction on the outer circle.
    // Skip markers when the axial mean is undefined.
    if (resultant > 1e-12) {

        meanDX = radius * cos(meanDirection);
        meanDY = radius * sin(meanDirection);

        markerRadius = 7;

        for (side = 0; side < 2; side++) {

            sign = 1;
            if (side == 1)
                sign = -1;

            markerX = centerX + sign * meanDX;
            markerY = centerY - sign * meanDY;

            // White border keeps the marker visible over the spokes.
            setColor(255, 255, 255);
            fillOval(
                markerX - markerRadius - 2,
                markerY - markerRadius - 2,
                2 * (markerRadius + 2),
                2 * (markerRadius + 2)
            );

            // Red mean-direction marker.
            setColor(220, 40, 40);
            fillOval(
                markerX - markerRadius,
                markerY - markerRadius,
                2 * markerRadius,
                2 * markerRadius
            );
        }
    }

    
    
    
    // Mark the center.
    setColor(0, 0, 0);
    fillOval(centerX - 3, centerY - 3, 6, 6);

    // Angle labels Note: while images are x2East y2South, angles
    setFont("SansSerif", 15);
    drawString("0 / E", centerX + radius + 12, centerY + 5);
    drawString("90 / N", centerX - 26, centerY - radius - 15);
    drawString("180 / W", centerX - radius - 82, centerY + 5);
    drawString("270 / S", centerX - 30, centerY + radius + 25);

    // Values corresponding to the radial reference circles.
    setFont("SansSerif", 12);
    setColor(80, 80, 80);

    labelAngle = PI / 8;

    for (k = 1; k <= 4; k++) {

        r = radius * k / 4;
        radialValue = maxBin * k / 4;

        drawString(
            d2s(radialValue, 2),
            centerX + r * cos(labelAngle) + 5,
            centerY - r * sin(labelAngle) - 5
        );
    }

    // Summary at bottom left.
    setColor(0, 0, 0);
    setFont("SansSerif", 14);

    radialQuantity = "Sum of weights";
    if (weightMode == "None: pixel counts")
        radialQuantity = "Pixel count";

    drawString(
        "Radial scale: " + radialQuantity + " per axial bin",
        35, 855
    );

    drawString("Axial mean: " + meanText, 35, 882);

    drawString(
        "Axial resultant length: " + d2s(resultant, 4),
        35, 909
    );

    drawString(
        "Total weight: " + d2s(totalWeight, 4),
        35, 936
    );

    // Eigenvalue label at bottom right.
    boxX = 590;
    boxY = 835;
    boxWidth = 380;
    boxHeight = 115;

    setColor(245, 245, 245);
    fillRect(boxX, boxY, boxWidth, boxHeight);

    setColor(150, 150, 150);
    setLineWidth(1);
    drawRect(boxX, boxY, boxWidth, boxHeight);

    setColor(0, 0, 0);
    setFont("SansSerif", 15, "bold");

    eigenHeading = "Weighted orientation eigenvalues";
    if (weightMode == "None: pixel counts")
        eigenHeading = "Orientation eigenvalues";

    drawString(eigenHeading, boxX + 15, boxY + 25);

    setFont("SansSerif", 15);

    drawString(
        "Min = " + d2s(eigenMin, 4),
        boxX + 15, boxY + 52
    );

    drawString(
        "Max = " + d2s(eigenMax, 4),
        boxX + 15, boxY + 77
    );

    drawString("Normalized sum = 1", boxX + 15, boxY + 101);

    setFont("SansSerif", 12);
    setColor(80, 80, 80);
    drawString(
        "Mirroring is for display only; statistics use each retained pixel once.",
        35, 980
    );

    // -------------------------------------------------------------
    // Write statistics to the Log.
    // -------------------------------------------------------------

    print("");
    print("Structure tensor orientation analysis");
    print("Energy image: " + energyTitle);
    print("Coherency image: " + coherencyTitle);
    print("Direction image: " + directionTitle);
    print("Weighting: " + weightMode);

    if (weightMode == "Another open image")
        print("Weight image: " + weightTitle);

    print("Retained pixels: " + d2s(nValid, 0));
    print("Pixels with positive weight: " + d2s(nPositiveWeight, 0));
    print("Total weight: " + d2s(totalWeight, 6));
    print("Axial mean direction: " + meanText);
    print("Axial resultant length: " + d2s(resultant, 6));

    print("Normalized orientation tensor:");
    print(
        "  [" + d2s(Mxx, 6) + ", " + d2s(Mxy, 6) + "]"
    );
    print(
        "  [" + d2s(Mxy, 6) + ", " + d2s(Myy, 6) + "]"
    );

    print("Minimum eigenvalue: " + d2s(eigenMin, 6));
    print("Maximum eigenvalue: " + d2s(eigenMax, 6));

    // Optional table contains only the original half-circle bins.
    if (showTable) {

        BinCenter_deg = newArray(bins);
        BinValue = newArray(bins);

        for (b = 0; b < bins; b++) {
            BinCenter_deg[b] = (b + 0.5) * 180 / bins;
            BinValue[b] = histogram[b];
        }

        Array.show(
            "Axial histogram",
            BinCenter_deg,
            BinValue
        );
    }

    selectImage(plotID);
    showProgress(1);
    showStatus("Structure tensor orientation analysis complete.");
}


/*
 * Read the current plane of a grayscale image.
 * Pixels are stored in row-major order.
 */
function readPlane(title, expectedWidth, expectedHeight) {

    selectWindow(title);

    if (bitDepth == 24)
        exit(
            "RGB input is not supported:\n" + title +
            "\nUse a grayscale numeric image."
        );

    w = getWidth();
    h = getHeight();

    if (w != expectedWidth || h != expectedHeight)
        exit(
            "Image dimensions do not match:\n" + title +
            "\nAll selected images must have identical width and height."
        );

    values = newArray(w * h);

    showStatus("Reading: " + title);

    for (y = 0; y < h; y++) {
        for (x = 0; x < w; x++)
            values[y * w + x] = getPixel(x, y);

        if (y % 50 == 0)
            showProgress(y, h);
    }

    return values;
}


/*
 * Exclude NaN and infinities.
 * The bound is far above the finite range of ImageJ 32-bit pixels.
 */
function finiteValue(value) {
    return !isNaN(value) && abs(value) < 1e300;
}
